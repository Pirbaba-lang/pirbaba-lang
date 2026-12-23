# Pirbaba seed compiler module: types_ext (included by compiler/seed/main.s, in order).
# ---- slice B helpers: tuple/slice/char/f32/ints/SIMD ----
# kinds: 38 i8 39 i16 40 i32 41 u8 42 u16 43 u32 44 u64 45 usize
#        46 isize 47 char 48 f32. Tuple/slice/SIMD are synthetic
# struct decls (296=3, cat at 464: 1 tuple 2 &[T] 3 &mut [T]
# 4 i64x4 5 f64x2; slice elem kind/aux at 472/480).
lang_is_int: # rax kind -> rax 1/0
    cmp $38,%rax; jb 9f; cmp $46,%rax; ja 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
lang_is_scalar: # rax kind -> rax 1/0
    cmp $38,%rax; jb 9f; cmp $48,%rax; ja 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
lang_cat: # rdi kind rsi aux -> rax cat or 0
    cmp $6,%rdi; jne 9f
    mov %rsi,%rax; call struct_entry
    cmpq $3,296(%rax); jne 9f; mov 464(%rax),%rax; ret
9:  xor %eax,%eax; ret
lang_holder: # rdi kind rsi aux -> rax 0 none 1 shared 2 mut (slice)
    call lang_cat; cmp $2,%rax; je 1f; cmp $3,%rax; je 2f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
2:  mov $2,%rax; ret
lang_lit_ok: # rdi kind rsi val -> rax 1/0
    cmp $44,%rdi; je 44f; cmp $45,%rdi; je 44f
    lea lang_lo_tab(%rip),%rax; mov %rdi,%rcx; sub $38,%rcx
    cmp (%rax,%rcx,8),%rsi; jl 9f
    lea lang_hi_tab(%rip),%rax; cmp (%rax,%rcx,8),%rsi; jg 9f
    cmp $47,%rdi; jne 8f
    cmp $55296,%rsi; jb 8f; cmp $57343,%rsi; jbe 9f
8:  mov $1,%rax; ret
44: test %rsi,%rsi; js 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
lang_emit_range: # rdi kind; emitted value in %rax, trap if out of range
    cmp $44,%rdi; je 9f; cmp $45,%rdi; je 9f
    cmp $46,%rdi; je 9f; cmp $48,%rdi; je 9f
    push %rdi; lea s46s_movabs_rcx(%rip),%rsi; call emits
    pop %rdi; push %rdi
    lea lang_hi_tab(%rip),%rax; mov %rdi,%rcx; sub $38,%rcx
    mov (%rax,%rcx,8),%rax; call emitnum
    lea s46s_range_cmp(%rip),%rsi; call emits; pop %rdi
    cmp $47,%rdi; jne 9f
    lea s46s_char_surr(%rip),%rsi; call emits
9:  ret
lang_emit_trunc: # rdi kind; emitted %rax -> canonical value of kind
    cmp $38,%rdi; je 38f; cmp $39,%rdi; je 39f; cmp $40,%rdi; je 40f
    cmp $41,%rdi; je 41f; cmp $42,%rdi; je 42f; cmp $43,%rdi; je 43f
    cmp $47,%rdi; je lang_emit_range
    cmp $48,%rdi; je 48f; ret
38: lea s46s_tr38(%rip),%rsi; jmp emits
39: lea s46s_tr39(%rip),%rsi; jmp emits
40: lea s46s_tr40(%rip),%rsi; jmp emits
41: lea s46s_tr41(%rip),%rsi; jmp emits
42: lea s46s_tr42(%rip),%rsi; jmp emits
43: lea s46s_tr43(%rip),%rsi; jmp emits
48: lea s46s_tr48(%rip),%rsi; jmp emits
lang_rhs_ok: # rdi ltype; expr_type/lang_lit describe RHS in %rax
    cmp expr_type(%rip),%rdi; je 9f
    cmpq $1,expr_type(%rip); jne 1f
    cmpq $1,lang_lit(%rip); jne die_type
    mov lang_litval(%rip),%rsi; call lang_lit_ok
    test %rax,%rax; jz die_type; ret
1:  cmp $48,%rdi; jne die_type
    cmpq $28,expr_type(%rip); jne die_type
    cmpq $2,lang_lit(%rip); jne die_type
    mov $48,%rdi; call lang_emit_trunc
    movq $48,expr_type(%rip)
9:  ret
lang_synth: # globals lang_syn_* -> rax decl idx (dedup/create)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx; push %r12
    xor %rbx,%rbx
1:  cmp structcount(%rip),%rbx; jae 2f
    mov %rbx,%rax; call struct_entry; mov %rax,-8(%rbp)
    cmpq $3,296(%rax); jne 19f
    mov lang_syn_cat(%rip),%rcx; cmp %rcx,464(%rax); jne 19f
    mov lang_syn_n(%rip),%rcx; cmp %rcx,16(%rax); jne 19f
    mov lang_syn_ek(%rip),%rcx; cmp %rcx,472(%rax); jne 19f
    mov lang_syn_ea(%rip),%rcx; cmp %rcx,480(%rax); jne 19f
    xor %r12,%r12
11: cmp lang_syn_n(%rip),%r12; jae 12f
    mov -8(%rbp),%rax; lea 24(%rax),%rcx; mov %r12,%rdx; shl $5,%rdx; add %rdx,%rcx; cmp $8,%r12; jb .Lcl26m108; add $232,%rcx; .Lcl26m108:
    lea lang_syn_t(%rip),%rdx; mov (%rdx,%r12,8),%rdx; cmp %rdx,16(%rcx); jne 19f
    lea lang_syn_a(%rip),%rdx; mov (%rdx,%r12,8),%rdx; cmp %rdx,24(%rcx); jne 19f
    inc %r12; jmp 11b
12: mov %rbx,%rax; jmp 99f
19: inc %rbx; jmp 1b
2:  mov structcount(%rip),%rbx; cmp $256,%rbx; jae die
    incq structcount(%rip)
    mov %rbx,%rax; call struct_entry; mov %rax,-8(%rbp)
    mov %rax,%rdi; xor %eax,%eax; mov $64,%rcx; cld; rep stosq
    mov -8(%rbp),%rax
    mov lang_syn_n(%rip),%rcx; mov %rcx,16(%rax)
    movq $-1,288(%rax); movq $3,296(%rax)
    mov lang_syn_cat(%rip),%rcx; mov %rcx,464(%rax)
    mov lang_syn_ek(%rip),%rcx; mov %rcx,472(%rax)
    mov lang_syn_ea(%rip),%rcx; mov %rcx,480(%rax)
    xor %r12,%r12
21: cmp lang_syn_n(%rip),%r12; jae 22f
    mov -8(%rbp),%rax; lea 24(%rax),%rcx; mov %r12,%rdx; shl $5,%rdx; add %rdx,%rcx; cmp $8,%r12; jb .Lcl26m109; add $232,%rcx; .Lcl26m109:
    lea lang_syn_t(%rip),%rdx; mov (%rdx,%r12,8),%rdx; mov %rdx,16(%rcx)
    lea lang_syn_a(%rip),%rdx; mov (%rdx,%r12,8),%rdx; mov %rdx,24(%rcx)
    inc %r12; jmp 21b
22: xor %rdi,%rdi; mov %rbx,%rsi; call compute_decl_size
    mov %rbx,%rax
99: pop %r12; pop %rbx; leave; ret
lang_emit_arith: # rdi kind rsi op; emitted lhs %rax rhs %rcx -> %rax
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $48,%rdi; je 48f
    cmp $47,%rdi; je die_type
    cmpq $43,-16(%rbp); je 43f; cmpq $45,-16(%rbp); je 45f
    cmpq $42,-16(%rbp); je 42f
    # div/mod
    lea s46s_test_rcx(%rip),%rsi; call emits
    cmpq $44,-8(%rbp); je 471f; cmpq $45,-8(%rbp); je 471f
    lea s46s_sdiv_pre(%rip),%rsi; call emits
    cmpq $47,-16(%rbp); je 472f
    lea s46s_idiv_mod(%rip),%rsi; call emits; jmp 473f
472: lea s46s_idiv(%rip),%rsi; call emits
473: mov -8(%rbp),%rdi; call lang_emit_range; leave; ret
471: lea s46s_udiv_pre(%rip),%rsi; call emits
    cmpq $47,-16(%rbp); je 474f
    lea s46s_udiv_mod(%rip),%rsi; call emits; leave; ret
474: lea s46s_udiv(%rip),%rsi; call emits; leave; ret
43: lea s46s_add(%rip),%rsi; call emits; jmp 49f
45: lea s46s_sub(%rip),%rsi; call emits; jmp 49f
42: cmpq $44,-8(%rbp); je 421f; cmpq $45,-8(%rbp); je 421f
    lea s46s_imul(%rip),%rsi; call emits; jmp 49f
421: lea s_imul_rcx_nojo(%rip),%rsi; call emits; leave; ret
49: cmpq $44,-8(%rbp); je 491f; cmpq $45,-8(%rbp); je 491f
    cmpq $46,-8(%rbp); je 492f
    mov -8(%rbp),%rdi; call lang_emit_range; leave; ret
491: leave; ret
492: lea s46s_jo(%rip),%rsi; call emits; leave; ret
48: cmpq $37,-16(%rbp); je die_type
    lea s46s_f32_pre(%rip),%rsi; call emits
    cmpq $43,-16(%rbp); je 481f; cmpq $45,-16(%rbp); je 482f
    cmpq $42,-16(%rbp); je 483f
    lea s46s_divss(%rip),%rsi; jmp 484f
481: lea s46s_addss(%rip),%rsi; jmp 484f
482: lea s46s_subss(%rip),%rsi; jmp 484f
483: lea s46s_mulss(%rip),%rsi
484: call emits; lea s46s_f32_post(%rip),%rsi; call emits
    leave; ret
lang_emit_bitop: # rdi kind rsi op; lhs %rax rhs %rcx -> %rax
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmpq $38,-16(%rbp); je lb_and
    cmpq $124,-16(%rbp); je lb_or
    cmpq $94,-16(%rbp); je lb_xor
    # shift: amount in %rcx must be < width (unsigned: negatives trap)
    mov $64,%rax
    cmpq $38,-8(%rbp); je lb_w8
    cmpq $41,-8(%rbp); je lb_w8
    cmpq $39,-8(%rbp); je lb_w16
    cmpq $42,-8(%rbp); je lb_w16
    cmpq $40,-8(%rbp); je lb_w32
    cmpq $43,-8(%rbp); je lb_w32
    jmp lb_wgo
lb_w8: mov $8,%rax; jmp lb_wgo
lb_w16: mov $16,%rax; jmp lb_wgo
lb_w32: mov $32,%rax
lb_wgo:
    mov %rax,-24(%rbp)
    lea s_bit_cmpw(%rip),%rsi; call emits
    mov -24(%rbp),%rax; call emitnum
    lea s_bit_cmpw2(%rip),%rsi; call emits
    cmpq $60,-16(%rbp); je lb_shl
    cmpq $41,-8(%rbp); je lb_shr
    cmpq $42,-8(%rbp); je lb_shr
    cmpq $43,-8(%rbp); je lb_shr
    cmpq $44,-8(%rbp); je lb_shr
    cmpq $45,-8(%rbp); je lb_shr
    lea s_bit_sar(%rip),%rsi; call emits; jmp lb_trunc
lb_shr:
    lea s_bit_shr(%rip),%rsi; call emits; jmp lb_trunc
lb_shl:
    lea s_bit_shl(%rip),%rsi; call emits; jmp lb_trunc
lb_and:
    lea s_bit_and(%rip),%rsi; call emits; jmp lb_trunc
lb_or:
    lea s_bit_or(%rip),%rsi; call emits; jmp lb_trunc
lb_xor:
    lea s_bit_xor(%rip),%rsi; call emits
lb_trunc:
    cmpq $38,-8(%rbp); jb lb_done
    cmpq $46,-8(%rbp); ja lb_done
    mov -8(%rbp),%rdi; call lang_emit_trunc
lb_done:
    leave; ret
lang_emit_cmp: # rdi kind rsi code 0eq 1ne 2lt 3le 4gt 5ge; lhs %rax rhs %rcx
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $48,%rdi; je 48f
    lea s46s_cmp(%rip),%rsi; call emits
    cmpq $0,-16(%rbp); je 0f; cmpq $1,-16(%rbp); je 1f
    cmpq $44,-8(%rbp); je 44f; cmpq $45,-8(%rbp); je 44f
    cmpq $2,-16(%rbp); je 2f; cmpq $3,-16(%rbp); je 3f
    cmpq $4,-16(%rbp); je 4f
    lea s46s_setge(%rip),%rsi; jmp 9f
0:  lea s46s_sete(%rip),%rsi; jmp 9f
1:  lea s46s_setne(%rip),%rsi; jmp 9f
2:  lea s46s_setl(%rip),%rsi; jmp 9f
3:  lea s46s_setle(%rip),%rsi; jmp 9f
4:  lea s46s_setg(%rip),%rsi; jmp 9f
44: cmpq $2,-16(%rbp); je 442f; cmpq $3,-16(%rbp); je 443f
    cmpq $4,-16(%rbp); je 444f
    lea s46s_setae(%rip),%rsi; jmp 9f
442: lea s46s_setb(%rip),%rsi; jmp 9f
443: lea s46s_setbe(%rip),%rsi; jmp 9f
444: lea s46s_seta(%rip),%rsi; jmp 9f
48: lea s46s_f32_cmp_pre(%rip),%rsi; call emits
    cmpq $0,-16(%rbp); je 480f; cmpq $1,-16(%rbp); je 481f
    cmpq $2,-16(%rbp); je 482f; cmpq $3,-16(%rbp); je 483f
    cmpq $4,-16(%rbp); je 484f
    lea s46s_setae(%rip),%rsi; jmp 9f
480: lea s46s_f32_eq(%rip),%rsi; jmp 9f
481: lea s46s_f32_ne(%rip),%rsi; jmp 9f
482: lea s46s_f32_lt(%rip),%rsi; jmp 9f
483: lea s46s_f32_le(%rip),%rsi; jmp 9f
484: lea s46s_seta(%rip),%rsi
9:  call emits; lea s46s_movzb(%rip),%rsi; call emits
    leave; ret
lang_emit_simd: # rdi cat rsi op; lhs ptr %rax rhs ptr %rcx -> %rax temp ptr
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmpq $4,-8(%rbp); je 4f
    cmpq $37,-16(%rbp); je die_type
    mov $2,%rdi; call alloc_temp; mov %rax,-24(%rbp)
    lea s46s_push_rax(%rip),%rsi; call emits
    lea s46s_lea_slot_pre(%rip),%rsi; call emits
    mov -24(%rbp),%rax; inc %rax; call emit_slot_stack
    lea s46s_comma_rdx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    lea s46s_movdqu_rax(%rip),%rsi; call emits
    lea s46s_movdqu_rcx1(%rip),%rsi; call emits
    cmpq $43,-16(%rbp); je 51f; cmpq $45,-16(%rbp); je 52f
    cmpq $42,-16(%rbp); je 53f
    lea s46s_divpd(%rip),%rsi; jmp 54f
51: lea s46s_addpd(%rip),%rsi; jmp 54f
52: lea s46s_subpd(%rip),%rsi; jmp 54f
53: lea s46s_mulpd(%rip),%rsi
54: call emits
    lea s46s_movdqu_store(%rip),%rsi; call emits
    mov -24(%rbp),%rax; inc %rax; call emit_lea_slot
    pop %rbx; leave; ret
4:  cmpq $47,-16(%rbp); je die_type; cmpq $37,-16(%rbp); je die_type
    mov $4,%rdi; call alloc_temp; mov %rax,-24(%rbp)
    lea s46s_push_rax(%rip),%rsi; call emits
    lea s46s_lea_slot_pre(%rip),%rsi; call emits
    mov -24(%rbp),%rax; add $3,%rax; call emit_slot_stack
    lea s46s_comma_rdx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    cmpq $42,-16(%rbp); je 42f
    lea s46s_movdqu_rax(%rip),%rsi; call emits
    lea s46s_movdqu_rcx1(%rip),%rsi; call emits
    cmpq $43,-16(%rbp); je 41f
    lea s46s_psubq(%rip),%rsi; jmp 411f
41: lea s46s_paddq(%rip),%rsi
411: call emits
    lea s46s_movdqu_store(%rip),%rsi; call emits
    lea s46s_movdqu_rax16(%rip),%rsi; call emits
    lea s46s_movdqu_rcx1_16(%rip),%rsi; call emits
    cmpq $43,-16(%rbp); je 412f
    lea s46s_psubq(%rip),%rsi; jmp 413f
412: lea s46s_paddq(%rip),%rsi
413: call emits
    lea s46s_movdqu_store16(%rip),%rsi; call emits
    jmp 49f
42: xor %rbx,%rbx
421: cmp $4,%rbx; jae 49f
    lea s46s_mov_off_rax_r8(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum
    lea s46s_rax_r8_end(%rip),%rsi; call emits
    lea s46s_imul_off_rcx_r8(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum
    lea s46s_rcx_r8_jo(%rip),%rsi; call emits
    lea s46s_mov_r8_off_rdx(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum
    lea s46s_rdx_end(%rip),%rsi; call emits
    inc %rbx; jmp 421b
49: mov -24(%rbp),%rax; add $3,%rax; call emit_lea_slot
    pop %rbx; leave; ret
lang_utf8: # rdi ptr rsi end -> rax cp rdx len rcx ok(1/0)
    cmp %rsi,%rdi; jae 9f
    movzbq (%rdi),%rax; cmp $128,%rax; jae 1f
    mov $1,%rdx; mov $1,%rcx; ret
1:  cmp $194,%rax; jb 9f; cmp $224,%rax; jb 2f
    cmp $240,%rax; jb 3f; cmp $245,%rax; jae 9f
    lea 4(%rdi),%rcx; cmp %rsi,%rcx; ja 9f
    movzbq 1(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    movzbq 2(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    movzbq 3(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    and $7,%rax; shl $18,%rax
    movzbq 1(%rdi),%rcx; and $63,%rcx; shl $12,%rcx; or %rcx,%rax
    movzbq 2(%rdi),%rcx; and $63,%rcx; shl $6,%rcx; or %rcx,%rax
    movzbq 3(%rdi),%rcx; and $63,%rcx; or %rcx,%rax
    cmp $65536,%rax; jb 9f; cmp $1114111,%rax; ja 9f
    mov $4,%rdx; mov $1,%rcx; ret
3:  lea 3(%rdi),%rcx; cmp %rsi,%rcx; ja 9f
    movzbq 1(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    movzbq 2(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    and $15,%rax; shl $12,%rax
    movzbq 1(%rdi),%rcx; and $63,%rcx; shl $6,%rcx; or %rcx,%rax
    movzbq 2(%rdi),%rcx; and $63,%rcx; or %rcx,%rax
    cmp $2048,%rax; jb 9f
    cmp $55296,%rax; jb 31f; cmp $57343,%rax; jbe 9f
31: mov $3,%rdx; mov $1,%rcx; ret
2:  lea 2(%rdi),%rcx; cmp %rsi,%rcx; ja 9f
    movzbq 1(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    and $31,%rax; shl $6,%rax
    movzbq 1(%rdi),%rcx; and $63,%rcx; or %rcx,%rax
    cmp $128,%rax; jb 9f
    mov $2,%rdx; mov $1,%rcx; ret
9:  xor %eax,%eax; xor %edx,%edx; xor %ecx,%ecx; ret
lang_hex_val: # rcx byte -> rax 0..15 or -1
    cmp $48,%rcx; jb lang_hex_a; cmp $57,%rcx; ja lang_hex_a
    mov %rcx,%rax; sub $48,%rax; ret
lang_hex_a: cmp $97,%rcx; jb lang_hex_b; cmp $102,%rcx; ja lang_hex_b
    mov %rcx,%rax; sub $87,%rax; ret
lang_hex_b: cmp $65,%rcx; jb lang_hex_bad; cmp $70,%rcx; ja lang_hex_bad
    mov %rcx,%rax; sub $55,%rax; ret
lang_hex_bad: mov $-1,%rax; ret
lang_scan_char: # rdi ptr(at ') rsi end -> rax cp or -1, rdx consumed
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    lea 1(%rdi),%rax; cmp %rsi,%rax; jae 9f
    cmpb $92,1(%rdi); je 5f
    cmpb $39,1(%rdi); je 9f; cmpb $10,1(%rdi); je 9f
    lea 1(%rdi),%rdi; call lang_utf8
    test %rcx,%rcx; jz 9f
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -8(%rbp),%rax; add -32(%rbp),%rax; inc %rax
    cmp -16(%rbp),%rax; jae 9f
    cmpb $39,(%rax); jne 9f
    mov -24(%rbp),%rax; mov -32(%rbp),%rdx; add $2,%rdx
    leave; ret
5:  lea 2(%rdi),%rax; cmp %rsi,%rax; jae 9f
    movzbq 2(%rdi),%rax
    cmp $110,%rax; je 51f; cmp $116,%rax; je 52f; cmp $114,%rax; je 53f
    cmp $48,%rax; je 54f; cmp $92,%rax; je 55f; cmp $39,%rax; je 56f
    cmp $34,%rax; je 57f; cmp $101,%rax; je 50f; cmp $120,%rax; je 595f
    cmp $117,%rax; je 58f; jmp 9f
50: mov $27,%rax; jmp 59f
595: # \xHH: hex at +3,+4, closing quote +5, consumed 6
    mov -8(%rbp),%rax; lea 5(%rax),%rcx; cmp -16(%rbp),%rcx; jae 9f
    cmpb $39,5(%rax); jne 9f
    movzbq 3(%rax),%rcx; call lang_hex_val; cmp $0,%rax; jl 9f; shl $4,%rax; mov %rax,-24(%rbp)
    mov -8(%rbp),%rax; movzbq 4(%rax),%rcx; call lang_hex_val; cmp $0,%rax; jl 9f
    add -24(%rbp),%rax; mov %rax,-24(%rbp); mov $6,%rdx; leave; ret
51: mov $10,%rax; jmp 59f
52: mov $9,%rax; jmp 59f
53: mov $13,%rax; jmp 59f
54: xor %eax,%eax; jmp 59f
55: mov $92,%rax; jmp 59f
56: mov $39,%rax; jmp 59f
57: mov $34,%rax; jmp 59f
59: mov %rax,-24(%rbp)
    mov -8(%rbp),%rax; cmpb $39,3(%rax); jne 9f
    mov -24(%rbp),%rax; mov $4,%rdx; leave; ret
58: mov -8(%rbp),%rax; cmpb $123,3(%rax); jne 9f
    xor %rcx,%rcx; lea 4(%rax),%rdx
581: cmp -16(%rbp),%rdx; jae 9f
    movzbq (%rdx),%rax
    cmp $125,%rax; je 582f
    cmp $48,%rax; jb 583f; cmp $57,%rax; ja 583f; sub $48,%rax; jmp 584f
583: cmp $97,%rax; jb 585f; cmp $102,%rax; ja 585f; sub $87,%rax; jmp 584f
585: cmp $65,%rax; jb 9f; cmp $70,%rax; ja 9f; sub $55,%rax
584: shl $4,%rcx; add %rax,%rcx; cmp $1114111,%rcx; ja 9f
    inc %rdx; jmp 581b
582: lea 1(%rdx),%rax; cmp -16(%rbp),%rax; jae 9f
    cmpb $39,1(%rdx); jne 9f
    cmp $55296,%rcx; jb 586f; cmp $57343,%rcx; jbe 9f
586: mov %rcx,%rax; sub -8(%rbp),%rdx; add $2,%rdx; leave; ret
9:  mov $-1,%rax; xor %edx,%edx; leave; ret
valid_member_kind: # rax kind -> rax 1 if allowed as field/payload type (stored refs, scalars, tuple/slice/arrayref)
    cmp $1,%rax; je 1f; cmp $2,%rax; je 1f; cmp $6,%rax; je 1f
    cmp $7,%rax; je 1f; cmp $9,%rax; je 1f; cmp $10,%rax; je 1f
    cmp $13,%rax; je 1f; cmp $28,%rax; je 1f; cmp $33,%rax; je 1f
    cmp $36,%rax; je 1f; cmp $37,%rax; je 1f; cmp $49,%rax; je 1f
    cmp $3,%rax; je 1f; cmp $23,%rax; je 1f; cmp $51,%rax; je 1f; cmp $52,%rax; je 1f
    cmp $4,%rax; je 1f; cmp $5,%rax; je 1f; cmp $11,%rax; je 1f
    cmp $12,%rax; je 1f; cmp $16,%rax; je 1f; cmp $17,%rax; je 1f
    cmp $26,%rax; je 1f; cmp $27,%rax; je 1f; cmp $29,%rax; je 1f
    cmp $30,%rax; je 1f; cmp $31,%rax; je 1f; cmp $32,%rax; je 1f
    cmp $34,%rax; je 1f; cmp $35,%rax; je 1f
    cmp $38,%rax; jb 9f; cmp $48,%rax; ja 9f
1:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
# store member lifetime (parsed_lt_*) + validate declared.
# rdi which rsi idx rdx member
lang_member_lt_store:
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov -8(%rbp),%rax; shl $8,%rax; add -16(%rbp),%rax
    shl $5,%rax; add -24(%rbp),%rax; mov %rax,-32(%rbp)
    lea lang_member_lt_ptr(%rip),%rcx
    mov parsed_lt_ptr(%rip),%rax; mov -32(%rbp),%rdx
    mov %rax,(%rcx,%rdx,8)
    lea lang_member_lt_len(%rip),%rcx
    mov parsed_lt_len(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    cmpq $0,parsed_lt_len(%rip); je 99f
    lea lang_decl_lt_tab(%rip),%rcx
    mov -8(%rbp),%rax; shl $7,%rax; add -16(%rbp),%rax
    mov (%rcx,%rax,8),%rax; mov %rax,-40(%rbp)
    xor %rbx,%rbx
1:  cmp -40(%rbp),%rbx; jae die_lifetime
    mov -8(%rbp),%rax; shl $7,%rax; add -16(%rbp),%rax
    shl $1,%rax; add %rbx,%rax; mov %rax,-48(%rbp)
    lea lang_decl_lt_ptr(%rip),%rcx; mov (%rcx,%rax,8),%rdi
    lea lang_decl_lt_len(%rip),%rcx; mov -48(%rbp),%rax
    mov (%rcx,%rax,8),%rsi
    mov parsed_lt_ptr(%rip),%rdx; mov parsed_lt_len(%rip),%rcx
    push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jnz 99f
    inc %rbx; jmp 1b
99: pop %rbx; leave; ret
# parse_decl_type: rdi which(0 struct 1 enum), rsi decl idx, pos after name.
# Template: parse <args> (mixed lifetimes/types), instantiate.
# Concrete with lifetime params: optional <'a>, captured in parsed_lt_*.
# -> rax kind 6/7, parsed_aux decl idx.
parse_decl_type:
    push %rbp; mov %rsp,%rbp; sub $160,%rsp
    push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    movq $0,-104(%rbp); movq $0,-112(%rbp); movq $0,-120(%rbp)
    movq $0,parsed_lt_ptr(%rip); movq $0,parsed_lt_len(%rip)
    mov %rsi,%rax; test %rdi,%rdi; jnz 1f; call struct_entry; jmp 2f
1:  call enum_entry
2:  mov %rax,-128(%rbp)
    mov 296(%rax),%rax; mov %rax,-136(%rbp)
    mov -128(%rbp),%rax; mov 280(%rax),%rax; mov %rax,-24(%rbp)
    lea lang_decl_lt_tab(%rip),%rcx
    mov -8(%rbp),%rax; shl $7,%rax; add -16(%rbp),%rax
    mov (%rcx,%rax,8),%rax; mov %rax,-144(%rbp)
    call peekc; cmp $60,%rax; je 3f
    cmpq $1,-136(%rbp); je die_type
    mov -16(%rbp),%rax; mov %rax,parsed_aux(%rip)
    mov -8(%rbp),%rax; add $6,%rax; jmp 99f
3:  cmpq $1,-136(%rbp); je 31f
    cmpq $0,-144(%rbp); je die_type
31: mov $60,%rdi; call expectc; xor %rbx,%rbx
32: call peekc; cmp $39,%rax; jne 33f
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die_lifetime
    cmpq $0,-120(%rbp); jne 321f
    mov %rax,parsed_lt_ptr(%rip); mov %rdx,parsed_lt_len(%rip)
321: add %rdx,pos(%rip); incq -120(%rbp)
    jmp 34f
33: cmpq $1,-136(%rbp); jne die_type
    cmp -24(%rbp),%rbx; jae die_type
    mov parsed_lt_ptr(%rip),%rax; mov %rax,-104(%rbp)
    mov parsed_lt_len(%rip),%rax; mov %rax,-112(%rbp)
    # const-generic arg (kind50) among lifetime/type args
    mov -16(%rbp),%rax; cmpq $0,-8(%rbp); jne 332f; call struct_entry; jmp 333f
332: call enum_entry
333: mov 456(%rax),%rax; shr $48,%rax; mov %rbx,%rcx; shr %cl,%rax; test $1,%rax; jz 334f
    push %rbx; call cg_const_arg; pop %rbx
    lea -64(%rbp),%rcx; movq $50,(%rcx,%rbx,8)
    lea -96(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 34f
334:
    push %rbx; call parse_type; pop %rbx
    cmpq $0,-120(%rbp); je 331f
    mov -104(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -112(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
331:
    push %rax; push %rbx; call valid_member_kind; test %rax,%rax; jz die_type
    pop %rbx; pop %rax
    lea -64(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -96(%rbp),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    inc %rbx
34: mov $44,%rdi; call acceptc; test %rax,%rax; jnz 32b
    mov $62,%rdi; call expectc
    mov -120(%rbp),%rax; cmp -144(%rbp),%rax; ja die_lifetime
    cmpq $1,-136(%rbp); je 35f
    mov -120(%rbp),%rax; cmp -144(%rbp),%rax; jne die_lifetime
    mov -16(%rbp),%rax; mov %rax,parsed_aux(%rip)
    mov -8(%rbp),%rax; add $6,%rax; jmp 99f
35: cmp -24(%rbp),%rbx; jne die_type
    mov -24(%rbp),%rax; mov %rax,inst_n(%rip); xor %rbx,%rbx
36: cmp -24(%rbp),%rbx; jae 37f
    lea -64(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -96(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 36b
37: mov parsed_lt_ptr(%rip),%rax; mov %rax,-104(%rbp)
    mov parsed_lt_len(%rip),%rax; mov %rax,-112(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call instantiate
    mov %rax,parsed_aux(%rip)
    mov -104(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -112(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    mov -8(%rbp),%rax; add $6,%rax
99: pop %r12; pop %rbx; leave; ret
parse_proj_suffix: # rdi basek rsi baseaux -> rax proj kind or 0 (no ::)
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    call skip; mov pos(%rip),%rax
    cmpb $58,(%rax); jne 9f; cmpb $58,1(%rax); jne 9f
    addq $2,pos(%rip)
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    call kw_name_ok; test %rax,%rax; jnz die_trait
    mov -32(%rbp),%rax; add %rax,pos(%rip)
    # GAT argument <'a> / <T>
    movq $0,gat_arg_kind(%rip); movq $0,gat_arg_aux(%rip)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call gat_pkind_of
    mov %rax,-40(%rbp); movq $0,gat_pkind(%rip)
    call skip; mov pos(%rip),%rax; cmpb $60,(%rax); jne pps_noarg
    cmpq $0,-40(%rbp); jle die_trait
    incq pos(%rip)
    cmpq $1,-40(%rbp); jne pps_tyarg
    mov $39,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    movq $1,gat_pkind(%rip); jmp pps_argdone
pps_tyarg:
    call skip; mov pos(%rip),%rax; cmpb $39,(%rax); je die_trait
    call parse_type
    mov %rax,gat_arg_kind(%rip)
    mov parsed_aux(%rip),%rax; mov %rax,gat_arg_aux(%rip)
    movq $2,gat_pkind(%rip)
pps_argdone:
    mov $62,%rdi; call expectc
    jmp pps_resolve
pps_noarg:
    cmpq $0,-40(%rbp); jg die_trait
pps_resolve:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    mov -24(%rbp),%rdx; mov -32(%rbp),%rcx; call tr_resolve_projection
    mov tr_aux_out(%rip),%rcx; mov %rcx,parsed_aux(%rip)
    leave; ret
9:  xor %eax,%eax; leave; ret
lang_parse_tuple_type: # '(' consumed -> rax 6, parsed_aux synth idx
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    movq $1,lang_syn_cat(%rip); movq $0,lang_syn_ek(%rip); movq $0,lang_syn_ea(%rip)
    mov $41,%rdi; call acceptc; test %rax,%rax; jz 1f
    movq $0,lang_syn_n(%rip); call lang_synth
    mov %rax,parsed_aux(%rip); mov $6,%rax; pop %rbx; leave; ret
1:  xor %rbx,%rbx; movq $0,-8(%rbp)
2:  cmp $8,%rbx; jae die_type
    push %rbx; call parse_type; pop %rbx
    # HB4: generic element types (K, &K, &mut K) allowed in tuples;
    # subst_type substitutes them at instantiation.
    cmp $3,%rax; je die_type
    lea lang_syn_t(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea lang_syn_a(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    inc %rbx
    mov $44,%rdi; call acceptc; test %rax,%rax; jz 3f
    movq $1,-8(%rbp)
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz 4f
    jmp 2b
3:  mov $41,%rdi; call expectc
    cmpq $1,%rbx; jne 4f
    cmpq $0,-8(%rbp); jne 4f
    lea lang_syn_t(%rip),%rax; mov (%rax),%rax
    lea lang_syn_a(%rip),%rcx; mov (%rcx),%rcx; mov %rcx,parsed_aux(%rip)
    pop %rbx; leave; ret
4:  mov %rbx,lang_syn_n(%rip); call lang_synth
    mov %rax,parsed_aux(%rip); mov $6,%rax; pop %rbx; leave; ret
parse_type: # -> rax kind, parsed_aux, parsed_arrlen (arrays)
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    movq $0,parsed_arrlen(%rip); movq $0,parsed_aux(%rip)
    movq $0,parsed_lt_len(%rip); movq $0,parsed_lt_ptr(%rip)
    mov $40,%rdi; call acceptc; test %rax,%rax; jz pt_no_tuple
    call lang_parse_tuple_type; leave; ret
pt_no_tuple:
    mov $38,%rdi; call acceptc; test %rax,%rax; jz 1f
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 15f
    call peekident; test %rdx,%rdx; jz die_type
    mov %rax,parsed_lt_ptr(%rip); mov %rdx,parsed_lt_len(%rip)
    add %rdx,pos(%rip)
15: cmpq $0,for_lt_depth(%rip); je 151f
    cmpq $0,parsed_lt_len(%rip); je 151f
    call lt_id_of_parsed
151: mov parsed_lt_ptr(%rip),%rax; mov %rax,-40(%rbp)
    mov parsed_lt_len(%rip),%rax; mov %rax,-48(%rbp)
    mov $9,%rdi; call acceptkw; mov %rax,-8(%rbp)
    call peekc; cmp $91,%rax; jne 152f
    # &[T] slice vs &[T;N] array-ref: ';' at bracket depth 1 => array-ref
    mov pos(%rip),%rax; xor %rcx,%rcx
pt_ref_scan: cmp endp(%rip),%rax; jae pt_slice
    movzbq (%rax),%rdx; inc %rax
    cmp $91,%rdx; je pt_ref_open; cmp $93,%rdx; je pt_ref_close
    cmp $59,%rdx; jne pt_ref_scan; cmp $1,%rcx; je pt_ref_arr; jmp pt_ref_scan
pt_ref_open: inc %rcx; jmp pt_ref_scan
pt_ref_close: dec %rcx; jnz pt_ref_scan; jmp pt_slice
pt_ref_arr:
    call parse_type; cmp $3,%rax; jne die_type
    mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov -56(%rbp),%rdi; xor %rsi,%rsi; call pool_arg; mov %rax,-64(%rbp); mov %rdx,-72(%rbp)
    mov -56(%rbp),%rdi; mov $1,%rsi; call pool_arg; mov %rax,-80(%rbp)
    mov $51,%rdi; cmpq $0,-8(%rbp); je 153f; mov $52,%rdi
153: mov -64(%rbp),%rsi; mov -72(%rbp),%rdx; mov -80(%rbp),%rcx; xor %r8,%r8; call intern_type
    mov %rax,parsed_aux(%rip); mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    cmpq $0,-8(%rbp); jne 154f; mov $51,%rax; leave; ret
154: mov $52,%rax; leave; ret
152:
    call peekident; test %rdx,%rdx; jz die_type
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
    call kwid; cmp $16,%rax; jne 12f
    cmpq $0,-8(%rbp); jne die_type
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    mov $8,%rax; leave; ret
12: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call kwid
    cmp $58,%rax; jne 120f
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,%rdi; mov %rdx,%rsi; add %rdx,pos(%rip)
    call tr_find_trait; cmp $0,%rax; jl die_trait
    mov %rax,parsed_aux(%rip); mov %rax,%rdi; call tr_object_safe
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    cmpq $0,-8(%rbp); jne 119f; mov $21,%rax; leave; ret
119: mov $22,%rax; leave; ret
120: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call kwid
    cmp $43,%rax; jne 121f
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    mov $18,%rdi; xor %rsi,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz pt_ref_proj
    cmpq $0,tr_sig_mode(%rip); je 122f
    cmpq $0,-8(%rbp); jne 123f; mov $19,%rax; leave; ret
123: mov $20,%rax; leave; ret
122: cmpq $0,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_aux(%rip),%rax; mov %rax,parsed_aux(%rip)
    mov tr_ctx_kind(%rip),%rdi; mov -8(%rbp),%rsi; call tr_ref_kind
    test %rax,%rax; jz die_trait; leave; ret
pt_ref_proj: # rax proj/resolved kind, -8 mut, parsed_aux set
    cmp $33,%rax; jne 901f
    cmpq $0,-8(%rbp); jne 902f; mov $34,%rax; leave; ret
902: mov $35,%rax; leave; ret
901: mov %rax,%rdi; mov -8(%rbp),%rsi; call tr_ref_kind
    test %rax,%rax; jz die_type; leave; ret
121: xor %rcx,%rcx
127: cmp gp_n(%rip),%rcx; jae 128f
    lea gp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax; cmp -24(%rbp),%rax; jne 129f
    lea gp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rsi; xor %rdx,%rdx
1271: cmp -24(%rbp),%rdx; jae 1272f
    mov -16(%rbp),%rax; mov (%rax,%rdx),%al; cmp %al,(%rsi,%rdx); jne 129f
    inc %rdx; jmp 1271b
1272: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    mov %rcx,-56(%rbp)
    mov $13,%rdi; mov %rcx,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz pt_ref_proj
    mov -56(%rbp),%rcx
    cmpq $0,gp_concrete(%rip); je 1273f
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 1273f
    lea subst_aux(%rip),%rdx; mov (%rdx,%rcx,8),%rdx; mov %rdx,parsed_aux(%rip)
    cmp $6,%rax; jne 1274f
    cmpq $0,-8(%rbp); jne 1275f; mov $11,%rax; leave; ret
1275: mov $12,%rax; leave; ret
1274: cmp $28,%rax; jne 12741f
    cmpq $0,-8(%rbp); jne 12742f; mov $29,%rax; leave; ret
12742: mov $30,%rax; leave; ret
12741: cmp $2,%rax; jne 12743f
    cmpq $0,-8(%rbp); jne 12744f; mov $26,%rax; leave; ret
12744: mov $27,%rax; leave; ret
12743: cmp $7,%rax; jne 12745f
    cmpq $0,-8(%rbp); jne 12746f; mov $31,%rax; leave; ret
12746: mov $32,%rax; leave; ret
12745: cmp $33,%rax; jne 12747f
    cmpq $0,-8(%rbp); jne 12748f; mov $34,%rax; leave; ret
12748: mov $35,%rax; leave; ret
12747: cmp $13,%rax; jne 12749f
    cmpq $0,-8(%rbp); jne 1277f; mov $16,%rax; leave; ret
12749: cmp $1,%rax; jne die_type
    cmpq $0,-8(%rbp); jne 1276f; mov $4,%rax; leave; ret
1276: mov $5,%rax; leave; ret
1273: mov %rcx,parsed_aux(%rip)
    cmpq $0,-8(%rbp); jne 1277f; mov $16,%rax; leave; ret
1277: mov $17,%rax; leave; ret
129: inc %rcx; jmp 127b
128: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_struct
    cmp $0,%rax; jl 1281f
    mov %rax,-32(%rbp); mov -24(%rbp),%rax; add %rax,pos(%rip)
    xor %rdi,%rdi; mov -32(%rbp),%rsi; call parse_decl_type
    cmpq $0,-48(%rbp); je 1282f
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
1282:
    mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov $6,%rdi; mov %rax,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz pt_ref_proj
    mov -56(%rbp),%rax; mov %rax,parsed_aux(%rip)
    cmpq $0,-8(%rbp); jne 14f; mov $11,%rax; leave; ret
14: mov $12,%rax; leave; ret
1281: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_enum
    cmp $0,%rax; jl 13f
    mov %rax,-32(%rbp); mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $1,%rdi; mov -32(%rbp),%rsi; call parse_decl_type
    cmpq $0,-48(%rbp); je 1283f
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
1283:
    mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov $7,%rdi; mov %rax,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz pt_ref_proj
    mov -56(%rbp),%rax; mov %rax,parsed_aux(%rip)
    cmpq $0,-8(%rbp); jne 141f; mov $31,%rax; leave; ret
141: mov $32,%rax; leave; ret
13: call parse_type
    # HB3/CL5: &Option/&Result parse to placeholder kinds 61..64
    # so the parameter check rejects them by name (die_cl5) at
    # the parameter instead of a bare type mismatch here.
    cmp $9,%rax; jne 135f
    cmpq $0,-8(%rbp); jne 136f; mov $61,%rax; leave; ret
136: mov $62,%rax; leave; ret
135: cmp $10,%rax; jne 137f
    cmpq $0,-8(%rbp); jne 138f; mov $63,%rax; leave; ret
138: mov $64,%rax; leave; ret
137: cmp $1,%rax; je 131f; cmp $28,%rax; je 133f; cmp $2,%rax; jne die_type
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    cmpq $0,-8(%rbp); jne 132f; mov $26,%rax; leave; ret
132: mov $27,%rax; leave; ret
133: mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    cmpq $0,-8(%rbp); jne 134f; mov $29,%rax; leave; ret
134: mov $30,%rax; leave; ret
131: mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    cmpq $0,-8(%rbp); jne 11f; mov $4,%rax; leave; ret
11: mov $5,%rax; leave; ret
1:  mov $42,%rdi; call acceptc; test %rax,%rax; jnz pt_ptr
    mov $91,%rdi; call acceptc; test %rax,%rax; jz 2f
    call parse_type; mov %rax,-56(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-64(%rbp)
    cmpq $1,-56(%rbp); je 161f; cmpq $2,-56(%rbp); je 161f; cmpq $28,-56(%rbp); je 161f; cmpq $13,-56(%rbp); je 161f
    cmpq $38,-56(%rbp); jb die_type; cmpq $48,-56(%rbp); ja die_type
161: mov $59,%rdi; call expectc
    call scan_number; test %rdx,%rdx; jnz 162f
    call peekident; test %rdx,%rdx; jz die_type; mov %rax,-72(%rbp); mov %rdx,-80(%rbp); xor %rcx,%rcx
163: cmp gp_n(%rip),%rcx; jae die_type
    lea subst_kind(%rip),%rax; cmpq $50,(%rax,%rcx,8); jne 164f
    lea gp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax; cmp -80(%rbp),%rax; jne 164f
    lea gp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rsi; xor %rdx,%rdx
165: cmp -80(%rbp),%rdx; jae 166f; mov -72(%rbp),%rax; mov (%rax,%rdx),%al; cmp %al,(%rsi,%rdx); jne 164f; inc %rdx; jmp 165b
166: mov -80(%rbp),%rax; add %rax,pos(%rip)
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rax; test %rax,%rax; jnz 167f
    mov %rcx,%rax; inc %rax; neg %rax
167: jmp 168f
164: inc %rcx; jmp 163b
162: test %rax,%rax; jz die_bounds; cmp $8192,%rax; ja die_arrbig
168: mov %rax,parsed_arrlen(%rip); mov %rax,-72(%rbp)
    mov $93,%rdi; call expectc
    mov $3,%rdi; mov -56(%rbp),%rsi; mov -64(%rbp),%rdx; mov -72(%rbp),%rcx; xor %r8,%r8; call intern_type
    mov %rax,parsed_aux(%rip); mov $3,%rax; leave; ret
2:  # HRTB: for<'a> fn(...) -> ...
    mov lt_decl_count(%rip),%rax; mov %rax,-80(%rbp)
    call accept_for_lt; test %rax,%rax; jz pt_nofor
    incq for_lt_depth(%rip)
    call parse_type
    decq for_lt_depth(%rip)
    mov %rax,-88(%rbp)
    mov -80(%rbp),%rax; mov %rax,lt_decl_count(%rip)
    cmpq $23,-88(%rbp); jne die_type
    mov $23,%rax; leave; ret
pt_nofor:
    call peekident; test %rdx,%rdx; jz die_type
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp); call kwid
    cmp $58,%rax; je die_trait
    cmp $1,%rax; je pt_fn; cmp $64,%rax; je pt_fut; cmp $65,%rax; je pt_task
    cmp $62,%rax; je die_type; cmp $63,%rax; je die_type
    cmp $80,%rax; jb pt_no_lang; cmp $92,%rax; jbe pt_lang_scalar
pt_no_lang:
    cmp $11,%rax; je 21f; cmp $12,%rax; je 22f; cmp $75,%rax; je 221f
    cmp $17,%rax; je 23f; cmp $20,%rax; je 24f
    cmp $43,%rax; jne 25f
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $18,%rdi; xor %rsi,%rsi; call parse_proj_suffix
    test %rax,%rax; jz 252f; leave; ret
252: cmpq $0,tr_sig_mode(%rip); je 251f; mov $18,%rax; leave; ret
251: cmpq $0,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_aux(%rip),%rax; mov %rax,parsed_aux(%rip)
    mov tr_ctx_kind(%rip),%rax; leave; ret
25:
    # generic parameter name?
    xor %rcx,%rcx
25: cmp gp_n(%rip),%rcx; jae 26f
    lea gp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax; cmp -24(%rbp),%rax; jne 27f
    lea gp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rsi; xor %rdx,%rdx
28: cmp -24(%rbp),%rdx; jae 29f
    mov -16(%rbp),%rax; mov (%rax,%rdx),%al; cmp %al,(%rsi,%rdx); jne 27f
    inc %rdx; jmp 28b
29: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov %rcx,-56(%rbp)
    mov $13,%rdi; mov %rcx,%rsi; call parse_proj_suffix
    test %rax,%rax; jz 292f; leave; ret
292: mov -56(%rbp),%rcx
    cmpq $0,gp_concrete(%rip); je 291f
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 291f
    lea subst_aux(%rip),%rdx; mov (%rdx,%rcx,8),%rdx; mov %rdx,parsed_aux(%rip)
    leave; ret
291: mov %rcx,parsed_aux(%rip); mov $13,%rax; leave; ret
27: inc %rcx; jmp 25b
26: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_struct
    cmp $0,%rax; jl 261f
    mov %rax,-32(%rbp); mov -24(%rbp),%rax; add %rax,pos(%rip)
    xor %rdi,%rdi; mov -32(%rbp),%rsi; call parse_decl_type
    mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov $6,%rdi; mov %rax,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz 262f
    mov -56(%rbp),%rax; mov %rax,parsed_aux(%rip); mov $6,%rax
262: leave; ret
261: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_enum
    cmp $0,%rax; jl die_type
    mov %rax,-32(%rbp); mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $1,%rdi; mov -32(%rbp),%rsi; call parse_decl_type
    mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov $7,%rdi; mov %rax,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz 262b
    mov -56(%rbp),%rax; mov %rax,parsed_aux(%rip); mov $7,%rax; leave; ret
21: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $1,%rdi; xor %rsi,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz 262b; mov $1,%rax; leave; ret
22: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $2,%rdi; xor %rsi,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz 262b; mov $2,%rax; leave; ret
221: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $28,%rdi; xor %rsi,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz 262b; mov $28,%rax; leave; ret
23: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $60,%rdi; call expectc; call parse_type
    mov %rax,-32(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov -32(%rbp),%rax; call valid_member_kind; test %rax,%rax; jz die_type
    mov $62,%rdi; call expectc
    mov $9,%rdi; mov -32(%rbp),%rsi; mov -40(%rbp),%rdx
    xor %rcx,%rcx; xor %r8,%r8; call intern_type
    mov %rax,parsed_aux(%rip); mov $9,%rax; leave; ret
24: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $60,%rdi; call expectc; call parse_type
    mov %rax,-32(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov -32(%rbp),%rax; call valid_member_kind; test %rax,%rax; jz die_type
    mov $44,%rdi; call expectc; call parse_type
    mov %rax,-48(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov -48(%rbp),%rax; call valid_member_kind; test %rax,%rax; jz die_type
    mov $62,%rdi; call expectc
    mov $10,%rdi; mov -32(%rbp),%rsi; mov -40(%rbp),%rdx
    mov -48(%rbp),%rcx; mov -56(%rbp),%r8; call intern_type
    mov %rax,parsed_aux(%rip); mov $10,%rax; leave; ret
pt_slice: # &[T] / &mut [T]; -8 mut, -40/-48 lifetime
    incq pos(%rip); call parse_type
    mov %rax,-56(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-64(%rbp)
    cmpq $3,-56(%rbp); je die_type # HB4: &[K] generic slice allowed
    cmpq $8,-56(%rbp); je die_type; cmpq $21,-56(%rbp); je die_type
    cmpq $22,-56(%rbp); je die_type; cmpq $23,-56(%rbp); je die_type
    cmpq $24,-56(%rbp); je die_type; cmpq $25,-56(%rbp); je die_type
    mov -56(%rbp),%rax; call is_ref_type; test %rax,%rax; jnz die_type
    mov $93,%rdi; call expectc
    movq $2,lang_syn_cat(%rip)
    cmpq $0,-8(%rbp); je pt_slice_cat; movq $3,lang_syn_cat(%rip)
pt_slice_cat:
    movq $2,lang_syn_n(%rip)
    lea lang_syn_t(%rip),%rax; movq $1,(%rax); movq $1,8(%rax)
    lea lang_syn_a(%rip),%rax; movq $0,(%rax); movq $0,8(%rax)
    mov -56(%rbp),%rax; mov %rax,lang_syn_ek(%rip)
    mov -64(%rbp),%rax; mov %rax,lang_syn_ea(%rip)
    call lang_synth; mov %rax,parsed_aux(%rip)
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    mov $6,%rax; leave; ret
pt_lang_scalar: # rax kwid 80..92, -16 ptr -24 len
    cmp $91,%rax; jae pt_lang_simd
    sub $42,%rax; push %rax
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    pop %rax; leave; ret
pt_lang_simd:
    sub $87,%rax; mov %rax,lang_syn_cat(%rip)
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    movq $0,lang_syn_ek(%rip); movq $0,lang_syn_ea(%rip)
    lea lang_syn_a(%rip),%rax
    movq $0,(%rax); movq $0,8(%rax); movq $0,16(%rax); movq $0,24(%rax)
    lea lang_syn_t(%rip),%rax
    cmpq $4,lang_syn_cat(%rip); jne pt_lang_f64x2
    movq $4,lang_syn_n(%rip)
    movq $1,(%rax); movq $1,8(%rax); movq $1,16(%rax); movq $1,24(%rax)
    jmp pt_lang_synth
pt_lang_f64x2:
    movq $2,lang_syn_n(%rip)
    movq $28,(%rax); movq $28,8(%rax)
pt_lang_synth:
    call lang_synth; mov %rax,parsed_aux(%rip)
    mov $6,%rax; leave; ret
pt_fut:
    mov $24,%rax; jmp pt_fut_task
pt_task:
    mov $25,%rax
pt_fut_task:
    mov %rax,-64(%rbp)
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $60,%rdi; call expectc
    call parse_scalar_type; mov %rax,parsed_aux(%rip)
    mov $62,%rdi; call expectc
    mov -64(%rbp),%rax; leave; ret
pt_fn: # fn(P..)->R / kaj(..)->R, P,R i64|bool, 0..3 params
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    movq $0,-64(%rbp); movq $0,-72(%rbp)
    mov $40,%rdi; call expectc
pt_fn_loop:
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz pt_fn_ret
    cmpq $3,-64(%rbp); jae die_type
    # optional param name: ident ':' (not '::')
    call peekident; test %rdx,%rdx; jz pt_fn_type
    lea (%rax,%rdx),%rcx
pt_fn_ws:
    cmp endp(%rip),%rcx; jae pt_fn_type
    cmpb $32,(%rcx); je pt_fn_ws1; cmpb $9,(%rcx); je pt_fn_ws1
    cmpb $10,(%rcx); je pt_fn_ws1; cmpb $13,(%rcx); jne pt_fn_colon
pt_fn_ws1:
    inc %rcx; jmp pt_fn_ws
pt_fn_colon:
    cmpb $58,(%rcx); jne pt_fn_type
    cmpb $58,1(%rcx); je pt_fn_type
    add %rdx,pos(%rip); mov $58,%rdi; call expectc
pt_fn_type:
    call parse_type
    mov %rax,-72(%rbp); call sig_kind_ok; test %rax,%rax; jz die_type
    mov -64(%rbp),%rcx
    lea sig_in_kinds(%rip),%rax; mov -72(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea sig_in_auxes(%rip),%rax; mov parsed_aux(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    incq -64(%rbp)
    mov $44,%rdi; call acceptc; jmp pt_fn_loop
pt_fn_ret:
    mov $45,%rdi; call expectc; mov $62,%rdi; call expectc
    call parse_type
    mov %rax,sig_in_ret(%rip); call sig_kind_ok; test %rax,%rax; jz die_type
    mov parsed_aux(%rip),%rax; mov %rax,sig_in_retaux(%rip)
    mov -64(%rbp),%rax; mov %rax,sig_in_n(%rip)
    # zero unused kind/aux slots for a canonical intern key
    mov -64(%rbp),%rcx
pt_fn_zero:
    cmp $3,%rcx; jae pt_fn_enc
    lea sig_in_kinds(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea sig_in_auxes(%rip),%rax; movq $0,(%rax,%rcx,8)
    inc %rcx; jmp pt_fn_zero
pt_fn_enc:
    call sig_encode; mov %rax,parsed_aux(%rip)
    mov $23,%rax; leave; ret
pt_ptr: # *const T (36) / *mut T (37); bare *T is die_type
    mov $79,%rdi; call acceptkw; test %rax,%rax; jnz pt_ptr_const
    mov $9,%rdi; call acceptkw; test %rax,%rax; jz die_type
    movq $37,-64(%rbp); jmp pt_ptr_pointee
pt_ptr_const:
    movq $36,-64(%rbp)
pt_ptr_pointee:
    call parse_type
    mov %rax,-32(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-40(%rbp)
    cmpq $1,-32(%rbp); je pt_ptr_ok
    cmpq $2,-32(%rbp); je pt_ptr_ok
    cmpq $28,-32(%rbp); je pt_ptr_ok
    cmpq $6,-32(%rbp); je pt_ptr_ok
    cmpq $7,-32(%rbp); je pt_ptr_ok
    cmpq $9,-32(%rbp); je pt_ptr_ok
    cmpq $10,-32(%rbp); je pt_ptr_ok
    cmpq $13,-32(%rbp); je pt_ptr_ok
    cmpq $33,-32(%rbp); je pt_ptr_ok
    cmpq $36,-32(%rbp); je pt_ptr_ok
    cmpq $37,-32(%rbp); je pt_ptr_ok
    cmpq $38,-32(%rbp); jb die_type; cmpq $48,-32(%rbp); ja die_type
pt_ptr_ok:
    mov -64(%rbp),%rdi; mov -32(%rbp),%rsi; mov -40(%rbp),%rdx
    xor %rcx,%rcx; xor %r8,%r8; call intern_type
    mov %rax,parsed_aux(%rip); mov -64(%rbp),%rax; leave; ret
parse_scalar_type: # -> rax 1 i64 / 2 bool / 28 f64 (all spellings)
    call parse_type; cmp $1,%rax; je 1f; cmp $2,%rax; je 1f; cmp $28,%rax; jne die_type
1:  ret
scalar_code: # rax kind 1/2/28 -> rax code 0/1/2
    cmp $28,%rax; jne 1f; mov $2,%rax; ret
1:  dec %rax; ret
code_scalar: # rax code 0/1/2 -> rax kind 1/2/28
    cmp $2,%rax; jne 1f; mov $28,%rax; ret
1:  inc %rax; ret
check_i64_expr:
    cmpq $1,expr_type(%rip); jne die_type; ret

# --- prolog/epilog with backpatch: save only regs actually used ---
# needed: rbx/r12/r13/r14 if varcount>0/1/2/3, r15 if temp_used.
can_patch: # -> rax 1 if prolog still in outbuf with headroom
    mov flushctr(%rip),%rax; cmp prolog_flush(%rip),%rax; jne 9f
    cmpq $800000,outpos(%rip); ja 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
emit_saved_pushes: # push needed regs, -> rax count k
    xor %rbx,%rbx; xor %rcx,%rcx
1:  cmp $4,%rcx; jae 2f; cmp maxregcount(%rip),%rcx; jae 2f
    push %rcx; push %rbx; lea s_pushsp(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx
    lea varregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    pop %rbx; pop %rcx; inc %rbx; inc %rcx; jmp 1b
2:  cmpq $0,temp_used(%rip); je 3f
    push %rbx; lea s_push_r15(%rip),%rsi; call emits; pop %rbx; inc %rbx
3:  mov %rbx,%rax; ret
emit_restore: # restore needed regs (dynamic offsets)
    mov $8,%rbx; xor %rcx,%rcx
1:  cmp $4,%rcx; jae 2f; cmp maxregcount(%rip),%rcx; jae 2f
    push %rcx; push %rbx; lea s_mov_minus(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx; mov %rbx,%rax; call emitnum
    lea s_rbp_comma(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx
    lea varregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    pop %rbx; pop %rcx; add $8,%rbx; inc %rcx; jmp 1b
2:  cmpq $0,temp_used(%rip); je 3f
    push %rbx; lea s_mov_minus(%rip),%rsi; call emits; pop %rbx; push %rbx
    mov %rbx,%rax; call emitnum; lea s_rbp_r15(%rip),%rsi; call emits; pop %rbx
3:  ret
saved_count: # -> rax k
    mov maxregcount(%rip),%rax; cmp $4,%rax; jbe 1f; mov $4,%rax
1:  add temp_used(%rip),%rax; ret
frame_needed: # -> rax 1 if stack frame required
    cmpq $4,maxslot(%rip); ja 1f; cmpq $0,force_frame(%rip); jne 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
emit_frameless_epilog: # add $8 if k even; pop saved reverse; ret
    call saved_count; test $1,%rax; jnz 1f
    lea s_add8_rsp(%rip),%rsi; call emits
1:  cmpq $0,temp_used(%rip); je 2f
    lea s_pop_r15(%rip),%rsi; call emits
2:  mov maxregcount(%rip),%rcx; cmp $4,%rcx; jbe 21f; mov $4,%rcx
21:
3:  test %rcx,%rcx; jz 9f; dec %rcx; push %rcx
    lea s_popsp(%rip),%rsi; call emits; pop %rcx; push %rcx
    lea varregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    pop %rcx; jmp 3b
9:  lea s_ret_only(%rip),%rsi; jmp emits
backpatch_prolog: # rewrite full prolog placeholder with only-needed saves + comment pad
    call can_patch; test %rax,%rax; jz 9f
    push outpos(%rip)
    mov outpos(%rip),%rax; sub prolog_pos(%rip),%rax; push %rax # not used
    mov prolog_pos(%rip),%rax; mov %rax,outpos(%rip)
    call frame_needed; test %rax,%rax; jnz 5f
    # frameless: pushes only (+sub $8 if k even for call alignment)
    call emit_saved_pushes
    test $1,%rax; jnz 6f
    lea s_sub8_rsp(%rip),%rsi; call emits; jmp 6f
5:  lea s_prolog_head(%rip),%rsi; call emits
    call emit_saved_pushes # rax=k
    push %rax; lea s_subframe(%rip),%rsi; call emits; pop %rax
    # frame size: default 1016/1024, enlarged for many/large composite slots
    mov %rax,%rcx
    mov maxslot(%rip),%rax; add $8,%rax; shl $3,%rax
    add $15,%rax; and $-16,%rax
    test $1,%rcx; jz 1f
    cmp $1016,%rax; jae 11f; mov $1016,%rax; jmp 2f
11: add $8,%rax; jmp 2f
1:  cmp $1024,%rax; jae 2f; mov $1024,%rax
2:  call emitnum; lea s_rsp_nl(%rip),%rsi; call emits
6:
    # pad to original prolog end: prolog_pos + prolog_len
    mov prolog_pos(%rip),%rax; add prolog_len(%rip),%rax; sub outpos(%rip),%rax
    test %rax,%rax; jle 8f
    push %rax; lea s_hash(%rip),%rsi; call emits; pop %rax; sub $2,%rax
3:  test %rax,%rax; jle 4f; push %rax; lea s_space(%rip),%rsi; call emits; pop %rax; dec %rax; jmp 3b
4:  lea s_nl(%rip),%rsi; call emits
8:  pop %rax; pop %rax; mov %rax,outpos(%rip)
9:  ret


# decls: structs/enums 128 x 512B: name ptr,len,count, 8x(ptr,len,type,aux)
# 280 nparams/nargs 288 base template 296 kind(0 concrete 1 template
# 2 instantiation) 304 size 312 enum payload size 320 param names x4
# 384 instantiation args x4 (kind,aux) 448 size-visiting flag
find_decl: # rax ptr rdx len, decl_base/decl_count -> rax idx or -1
    push %rbx; push %r12; push %r13; mov %rax,%r12; mov %rdx,%r13; xor %rbx,%rbx
1:  cmp decl_count(%rip),%rbx; jae 9f
    mov decl_base(%rip),%rsi; mov %rbx,%rax; imul $1792,%rax; add %rax,%rsi
    cmp 8(%rsi),%r13; jne 8f; mov (%rsi),%rdi; xor %rcx,%rcx
2:  cmp %r13,%rcx; jae 7f; mov (%r12,%rcx),%al; cmp %al,(%rdi,%rcx); jne 8f; inc %rcx; jmp 2b
7:  mov %rbx,%rax; jmp 10f
8:  inc %rbx; jmp 1b
9:  mov $-1,%rax
10: pop %r13; pop %r12; pop %rbx; ret
find_struct:
    lea structs(%rip),%rcx; mov %rcx,decl_base(%rip)
    mov structcount(%rip),%rcx; mov %rcx,decl_count(%rip); jmp find_decl
find_enum:
    lea enums(%rip),%rcx; mov %rcx,decl_base(%rip)
    mov enumcount(%rip),%rcx; mov %rcx,decl_count(%rip); jmp find_decl
decl_entry: # rax idx, decl_base -> rax entry (CL26 stride 1792)
    imul $1792,%rax; add decl_base(%rip),%rax; ret
struct_entry:
    lea structs(%rip),%rcx; mov %rcx,decl_base(%rip); jmp decl_entry
enum_entry:
    lea enums(%rip),%rcx; mov %rcx,decl_base(%rip); jmp decl_entry
decl_entry_for: # rdi kind rsi aux -> rax entry
    mov %rsi,%rax; cmp $7,%rdi; je enum_entry
    cmp $31,%rdi; je enum_entry; cmp $32,%rdi; je enum_entry
    jmp struct_entry
intern_type: # rdi kind rsi a0k rdx a0aux rcx a1k r8 a1aux -> rax id>=1
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,%r12; mov %rsi,%r13; mov %rdx,%r14; mov %rcx,%r15
    push %r8; xor %rbx,%rbx
1:  cmp poolcount(%rip),%rbx; jae 2f
    lea typepool(%rip),%rax; mov %rbx,%rcx; shl $6,%rcx; add %rcx,%rax
    cmp %r12,(%rax); jne 8f; cmp %r13,8(%rax); jne 8f
    cmp %r14,16(%rax); jne 8f; cmp %r15,24(%rax); jne 8f
    mov (%rsp),%rcx; cmp %rcx,32(%rax); jne 8f
    mov intern_x1(%rip),%rcx; cmp %rcx,40(%rax); jne 8f
    mov intern_x2(%rip),%rcx; cmp %rcx,48(%rax); jne 8f
    lea 1(%rbx),%rax; jmp 9f
8:  inc %rbx; jmp 1b
2:  cmp $512,%rbx; jae die
    lea typepool(%rip),%rax; mov %rbx,%rcx; shl $6,%rcx; add %rcx,%rax
    mov %r12,(%rax); mov %r13,8(%rax); mov %r14,16(%rax)
    mov %r15,24(%rax); mov (%rsp),%rcx; mov %rcx,32(%rax)
    mov intern_x1(%rip),%rcx; mov %rcx,40(%rax)
    mov intern_x2(%rip),%rcx; mov %rcx,48(%rax)
    incq poolcount(%rip); lea 1(%rbx),%rax
9:  movq $0,intern_x1(%rip); movq $0,intern_x2(%rip)
    pop %r8; pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
pool_arg: # rdi aux rsi idx -> rax kind rdx aux (0,0 if aux=0)
    test %rdi,%rdi; jz 9f
    lea typepool(%rip),%rax; dec %rdi; shl $6,%rdi; add %rdi,%rax
    test %rsi,%rsi; jnz 1f; mov 16(%rax),%rdx; mov 8(%rax),%rax; ret
1:  mov 32(%rax),%rdx; mov 24(%rax),%rax; ret
9:  xor %eax,%eax; xor %edx,%edx; ret
compute_decl_size: # rdi which rsi idx -> rax size (cached at 304)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rsi,%rax; test %rdi,%rdi; jnz 1f; call struct_entry; jmp 2f
1:  call enum_entry
2:  mov %rax,-24(%rbp); cmpq $0,304(%rax); je 3f; mov 304(%rax),%rax; jmp 99f
3:  cmpq $0,448(%rax); jne die_type; movq $1,448(%rax)
    movq $0,-32(%rbp); xor %rbx,%rbx
4:  mov -24(%rbp),%rax; cmp 16(%rax),%rbx; jae 5f
    lea 24(%rax),%rsi; mov %rbx,%rax; shl $5,%rax; add %rax,%rsi; cmp $8,%rbx; jb .Lcl26m110; add $232,%rsi; .Lcl26m110:
    cmpq $0,16(%rsi); je 41f
    mov 16(%rsi),%rax; mov 24(%rsi),%rdi; push %rbx; call type_size; pop %rbx
    cmpq $0,-8(%rbp); jne 42f; add %rax,-32(%rbp); jmp 41f
42: cmp -32(%rbp),%rax; jbe 41f; mov %rax,-32(%rbp)
41: inc %rbx; jmp 4b
5:  mov -24(%rbp),%rax; movq $0,448(%rax)
    cmpq $0,-8(%rbp); jne 6f
    mov -32(%rbp),%rax; test %rax,%rax; jnz 51f; mov $1,%rax; mov %rax,-32(%rbp)
51: mov -24(%rbp),%rcx; mov %rax,304(%rcx); jmp 99f
6:  cmpq $0,-32(%rbp); jne 61f; movq $1,-32(%rbp)
61: mov -24(%rbp),%rcx; mov -32(%rbp),%rax; mov %rax,312(%rcx)
    inc %rax; mov %rax,304(%rcx)
99: pop %r12; pop %rbx; leave; ret
type_size: # rax kind, rdi aux -> rax slots
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rax,-8(%rbp); mov %rdi,-16(%rbp)
    incq size_depth(%rip); cmpq $64,size_depth(%rip); ja die_type
    cmpq $6,-8(%rbp); je 6f; cmpq $7,-8(%rbp); je 7f
    cmpq $9,-8(%rbp); je 9f; cmpq $10,-8(%rbp); je 10f
    cmpq $8,-8(%rbp); je 8f; cmpq $21,-8(%rbp); je 8f
    cmpq $22,-8(%rbp); je 8f; cmpq $23,-8(%rbp); je 8f
    cmpq $24,-8(%rbp); je 8f; cmpq $25,-8(%rbp); je 8f
    cmpq $33,-8(%rbp); je 33f; cmpq $49,-8(%rbp); je 33f
    cmpq $3,-8(%rbp); je 34f
    mov $1,%rax; jmp 99f
34: mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; cmp $1,%rax; jl 341f; jmp 99f
341: mov $1,%rax; jmp 99f
33: mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call subst_type
    cmp -8(%rbp),%rax; jne 331f
    cmp -16(%rbp),%rdx; je 8b
331: mov %rdx,%rdi; call type_size; jmp 99f
8:  mov $2,%rax; jmp 99f
6:  xor %rdi,%rdi; mov -16(%rbp),%rsi; call compute_decl_size; jmp 99f
7:  mov $1,%rdi; mov -16(%rbp),%rsi; call compute_decl_size; jmp 99f
9:  cmpq $0,-16(%rbp); je 8b
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    test %rax,%rax; jz 8b; mov %rdx,%rdi; call type_size; inc %rax; jmp 99f
10: cmpq $0,-16(%rbp); je 8b
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    test %rax,%rax; jz 101f; mov %rdx,%rdi; call type_size; jmp 102f
101: mov $1,%rax
102: mov %rax,-24(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    test %rax,%rax; jz 103f; mov %rdx,%rdi; call type_size; jmp 104f
103: mov $1,%rax
104: cmp -24(%rbp),%rax; jae 105f; mov -24(%rbp),%rax
105: inc %rax
99: decq size_depth(%rip); leave; ret
member_info: # rdi entry rsi idx -> member_type/aux/off/size
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); movq $0,member_off(%rip)
    xor %rbx,%rbx
1:  cmp -16(%rbp),%rbx; jae 2f
    mov -8(%rbp),%rax; lea 24(%rax),%rsi; mov %rbx,%rax; shl $5,%rax; add %rax,%rsi; cmp $8,%rbx; jb .Lcl26m111; add $232,%rsi; .Lcl26m111:
    cmpq $0,16(%rsi); je 11f
    mov 16(%rsi),%rax; mov 24(%rsi),%rdi
    cmp $13,%rax; je mi_ph; cmp $14,%rax; jne mi_sz
mi_ph: cmp $4,%rdi; jae mi_sz
    lea subst_kind(%rip),%rcx; mov (%rcx,%rdi,8),%rax
    test %rax,%rax; jz mi_decl; cmp $13,%rax; je mi_decl; cmp $14,%rax; je mi_decl
    lea subst_aux(%rip),%rcx; mov (%rcx,%rdi,8),%rdi; jmp mi_sz
mi_decl: mov -8(%rbp),%rcx; cmpq $2,296(%rcx); jne mi_sz1
    cmp 280(%rcx),%rdi; jae mi_sz1
    lea 384(%rcx),%rcx; shl $4,%rdi; add %rdi,%rcx
    mov (%rcx),%rax; mov 8(%rcx),%rdi; jmp mi_sz
mi_sz1: mov $13,%rax; xor %rdi,%rdi
mi_sz: push %rbx; call type_size; pop %rbx
    add %rax,member_off(%rip)
11: inc %rbx; jmp 1b
2:  mov -8(%rbp),%rax; lea 24(%rax),%rsi; mov -16(%rbp),%rax; shl $5,%rax; add %rax,%rsi; cmpq $8,-16(%rbp); jb .Lcl26m112; add $232,%rsi; .Lcl26m112:
    mov 16(%rsi),%rax; mov %rax,member_type(%rip)
    mov 24(%rsi),%rax; mov %rax,member_aux(%rip)
    cmpq $0,member_type(%rip); jne 3f; movq $0,member_size(%rip); jmp 9f
3:  mov member_type(%rip),%rax; mov member_aux(%rip),%rdi; call type_size
    mov %rax,member_size(%rip)
9:  pop %rbx; leave; ret
find_member: # rax decl entry, rsi name ptr, rdx len -> rax idx or -1
    push %rbx; push %r12; push %r13; push %r14
    mov %rax,%r12; mov %rsi,%r13; mov %rdx,%r14; xor %rbx,%rbx
1:  cmp 16(%r12),%rbx; jae 9f
    lea 24(%r12),%rsi; mov %rbx,%rax; shl $5,%rax; add %rax,%rsi; cmp $8,%rbx; jb .Lcl26m113; add $232,%rsi; .Lcl26m113:
    cmp 8(%rsi),%r14; jne 8f; mov (%rsi),%rdi; xor %rcx,%rcx
2:  cmp %r14,%rcx; jae 7f; mov (%r13,%rcx),%al; cmp %al,(%rdi,%rcx); jne 8f; inc %rcx; jmp 2b
7:  push %rdx; push %r8
    mov 456(%r12),%rax; mov %rax,%rcx; mov $-1,%r8d; and %r8,%rcx
    mov $1,%rdx; mov %rbx,%r8
71: test %r8,%r8; jz 72f; shl $1,%rdx; dec %r8; jmp 71b
72: test %rdx,%rcx; jz 73f
    shr $32,%rax; push %rax; mov pos(%rip),%rdi; call origin_at; pop %rcx; and $65535,%rcx
    cmp %rcx,%rax; jne die_priv
73: # CL53 package-private mask at decl word 208 (byte 1664)
    mov 1664(%r12),%rcx; test %rdx,%rcx; jz 74f
    mov 456(%r12),%rax; shr $32,%rax; and $65535,%rax
    mov %rax,%rdi; call pkg_of_file; push %rax
    mov pos(%rip),%rdi; call origin_at; mov %rax,%rdi; call pkg_of_file
    pop %rcx; cmp %rcx,%rax; jne die_priv_pkg
74: pop %r8; pop %rdx
    mov %r12,%rdi; mov %rbx,%rsi; push %rbx; call member_info; pop %rbx
    mov %rbx,%rax; jmp 10f
8:  inc %rbx; jmp 1b
9:  mov $-1,%rax
10: pop %r14; pop %r13; pop %r12; pop %rbx; ret
type_has_param: # rdi kind rsi aux -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $13,%rdi; je 8f
    cmp $16,%rdi; je 8f; cmp $17,%rdi; je 8f
    cmp $23,%rdi; je thp_fn
    cmp $9,%rdi; je 9f; cmp $10,%rdi; je 10f
    cmp $6,%rdi; je 6f; cmp $7,%rdi; je 6f
    cmp $11,%rdi; je 6f; cmp $12,%rdi; je 6f
    cmp $31,%rdi; je 6f; cmp $32,%rdi; je 6f
    cmp $33,%rdi; je 33f; cmp $34,%rdi; je 33f; cmp $35,%rdi; je 33f
    cmp $36,%rdi; je 33f; cmp $37,%rdi; je 33f; cmp $49,%rdi; je 38f
    cmp $3,%rdi; je 39f; cmp $51,%rdi; je 39f; cmp $52,%rdi; je 39f
    xor %eax,%eax; jmp 99f
39: mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; cmp $0,%rax; jl 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param; jmp 99f
38: mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param
    test %rax,%rax; jnz 99f
    lea typepool(%rip),%rax; mov -16(%rbp),%rcx; dec %rcx; shl $6,%rcx
    add %rcx,%rax; mov 40(%rax),%rdi; mov 48(%rax),%rsi
    call type_has_param; jmp 99f
33: mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param; jmp 99f
8:  mov $1,%rax; jmp 99f
9:  mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param; jmp 99f
10: mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param
    test %rax,%rax; jnz 99f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param; jmp 99f
6:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call decl_entry_for
    cmpq $3,296(%rax); je thp_synth
    cmpq $2,296(%rax); jne 61f
    mov %rax,-24(%rbp); xor %rbx,%rbx
62: cmp 280(%rax),%rbx; jae 61f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov (%rcx),%rdi; mov 8(%rcx),%rsi; push %rbx; call type_has_param; pop %rbx
    test %rax,%rax; jnz 99f
    mov -24(%rbp),%rax; inc %rbx; jmp 62b
thp_synth: # HB4: synthetic tuple/slice generic elements
    cmpq $6,-8(%rbp); jne 61f
    mov %rax,-24(%rbp)
    cmpq $2,464(%rax); je thp_slice
    cmpq $3,464(%rax); jne thp_tuple
thp_slice:
    mov 472(%rax),%rdi; mov 480(%rax),%rsi; call type_has_param; jmp 99f
thp_tuple:
    cmpq $1,464(%rax); jne 61f
    xor %rbx,%rbx
thp_tloop:
    mov -24(%rbp),%rax; cmp 16(%rax),%rbx; jae 61f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmp $8,%rbx; jb thp_tmem; add $232,%rcx
thp_tmem:
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; push %rbx; call type_has_param; pop %rbx
    test %rax,%rax; jnz 99f
    inc %rbx; jmp thp_tloop
61: xor %eax,%eax
99: pop %rbx; leave; ret
thp_fn: # fn sig: any param/ret has generic param?
    mov -16(%rbp),%rdi; call sig_n; mov %rax,-32(%rbp)
    xor %rbx,%rbx
thp_fn_loop:
    cmp -32(%rbp),%rbx; jae thp_fn_ret
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_param; mov %rax,-40(%rbp)
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_paux; mov %rax,%rsi; mov -40(%rbp),%rdi
    push %rbx; call type_has_param; pop %rbx
    test %rax,%rax; jnz 99b
    inc %rbx; jmp thp_fn_loop
thp_fn_ret:
    mov -16(%rbp),%rdi; call sig_ret; mov %rax,-40(%rbp)
    mov -16(%rbp),%rdi; call sig_retaux; mov %rax,%rsi; mov -40(%rbp),%rdi
    call type_has_param; jmp 99b
subst_type: # rdi kind rsi aux -> rax kind rdx aux (subst_* context)
    push %rbp; mov %rsp,%rbp; sub $224,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $13,%rdi; je 13f
    cmp $16,%rdi; je 161f; cmp $17,%rdi; je 171f
    cmp $18,%rdi; je 18f; cmp $19,%rdi; je 18f; cmp $20,%rdi; je 18f
    cmp $33,%rdi; je 33f; cmp $34,%rdi; je 33f; cmp $35,%rdi; je 33f
    cmp $49,%rdi; je subst_gat
    cmp $3,%rdi; je subst_arr; cmp $51,%rdi; je subst_arr; cmp $52,%rdi; je subst_arr
    cmp $36,%rdi; je subst_ptr; cmp $37,%rdi; je subst_ptr
    cmp $23,%rdi; je subst_fn
    cmp $9,%rdi; je 9f; cmp $10,%rdi; je 10f
    cmp $6,%rdi; je 6f; cmp $7,%rdi; je 6f
    cmp $11,%rdi; je 6f; cmp $12,%rdi; je 6f
    cmp $31,%rdi; je 6f; cmp $32,%rdi; je 6f
    mov -8(%rbp),%rax; mov -16(%rbp),%rdx; jmp 99f
18: cmpq $0,subst_self_kind(%rip); je 61f
    cmpq $18,-8(%rbp); jne 181f
    mov subst_self_kind(%rip),%rax; mov subst_self_aux(%rip),%rdx; jmp 99f
181: mov subst_self_kind(%rip),%rdi
    xor %rsi,%rsi; cmpq $20,-8(%rbp); jne 182f; mov $1,%rsi
182: call tr_ref_kind; test %rax,%rax; jz die_trait
    mov subst_self_aux(%rip),%rdx; jmp 99f
33: # projection pool: a0 base kind/aux, a1 name ptr/len
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    cmp $13,%rax; je 331f; cmp $18,%rax; je 331f
    mov $-1,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -40(%rbp),%rcx; mov -48(%rbp),%r8; call tr_assoc_lookup
    test %rax,%rax; jz die_trait; cmp $2,%rax; jne 330f
    cmpq $33,-8(%rbp); jne 331f
    cmpq $13,assoc_out_kind(%rip); jne 331f
    mov assoc_out_kind(%rip),%rax; mov assoc_out_aux(%rip),%rdx; jmp 99f
330: cmpq $33,-8(%rbp); jne 332f
    mov assoc_out_kind(%rip),%rax; mov assoc_out_aux(%rip),%rdx; jmp 99f
332: cmpq $33,assoc_out_kind(%rip); jne 333f
    mov -8(%rbp),%rax; mov assoc_out_aux(%rip),%rdx; jmp 99f
333: mov assoc_out_kind(%rip),%rdi
    xor %rsi,%rsi; cmpq $35,-8(%rbp); jne 334f; mov $1,%rsi
334: call tr_ref_kind; test %rax,%rax; jz die_trait
    mov assoc_out_aux(%rip),%rdx; jmp 99f
331: mov $33,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -40(%rbp),%rcx; mov -48(%rbp),%r8; call intern_type
    mov %rax,%rdx; mov -8(%rbp),%rax; jmp 99f
subst_arr: # kind3/40/41 pool a0 elem, a1 len
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; mov %rax,-40(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    cmpq $0,-40(%rbp); jge 341f
    mov -40(%rbp),%rcx; neg %rcx; dec %rcx; cmp $4,%rcx; jae 341f
    lea subst_kind(%rip),%rax; cmpq $50,(%rax,%rcx,8); jne 341f
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 341f; mov %rax,-40(%rbp)
341: mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx; mov -40(%rbp),%rcx; xor %r8,%r8; call intern_type
    mov %rax,%rdx; mov -8(%rbp),%rax; jmp 99f
subst_gat: # kind38 pool: a0 base, a1 name, x1/x2 GAT arg
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    lea typepool(%rip),%rax; mov -16(%rbp),%rcx; dec %rcx; shl $6,%rcx
    add %rcx,%rax; mov 40(%rax),%rcx; mov %rcx,-56(%rbp)
    mov 48(%rax),%rcx; mov %rcx,-64(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi; call subst_type
    mov %rax,-56(%rbp); mov %rdx,-64(%rbp)
    cmpq $13,-24(%rbp); je subst_gat_defer
    cmpq $18,-24(%rbp); je subst_gat_defer
    movq $2,gat_pkind(%rip)
    mov $-1,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -40(%rbp),%rcx; mov -48(%rbp),%r8; call tr_assoc_lookup
    test %rax,%rax; jz die_trait; cmp $2,%rax; je subst_gat_defer
    mov assoc_out_kind(%rip),%rdi; mov assoc_out_aux(%rip),%rsi
    mov gat_slot(%rip),%rdx; mov -56(%rbp),%rcx; mov -64(%rbp),%r8
    call gat_subst_binding
    jmp 99f
subst_gat_defer:
    mov -56(%rbp),%rax; mov %rax,intern_x1(%rip)
    mov -64(%rbp),%rax; mov %rax,intern_x2(%rip)
    mov $49,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -40(%rbp),%rcx; mov -48(%rbp),%r8; call intern_type
    mov %rax,%rdx; mov $49,%rax; jmp 99f
subst_ptr: # recurse pointee, re-intern same ptr kind
    cmpq $0,-16(%rbp); je subst_ptr_id
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    xor %rcx,%rcx; xor %r8,%r8; call intern_type
    mov %rax,%rdx; mov -8(%rbp),%rax; jmp 99f
subst_ptr_id:
    mov -8(%rbp),%rax; mov -16(%rbp),%rdx; jmp 99f
13: cmp subst_n(%rip),%rsi; jae 131f
    lea subst_kind(%rip),%rax; mov (%rax,%rsi,8),%rax; test %rax,%rax; jz 131f
    lea subst_aux(%rip),%rdx; mov (%rdx,%rsi,8),%rdx; jmp 99f
131: mov $13,%rax; mov -16(%rbp),%rdx; jmp 99f
161: cmp subst_n(%rip),%rsi; jae 131f
    lea subst_kind(%rip),%rax; mov (%rax,%rsi,8),%rax; test %rax,%rax; jz 131f
    lea subst_aux(%rip),%rdx; mov (%rdx,%rsi,8),%rdx
    cmp $6,%rax; jne 162f; mov $11,%rax; jmp 99f
162: cmp $7,%rax; jne 1620f; mov $31,%rax; jmp 99f
1620: cmp $13,%rax; jne 1623f; mov $16,%rax; jmp 99f
1623: cmp $33,%rax; jne 1624f; mov $34,%rax; jmp 99f
1624: cmp $28,%rax; jne 1621f; mov $29,%rax; jmp 99f
1621: cmp $2,%rax; jne 1622f; mov $26,%rax; jmp 99f
1622: mov $4,%rax; jmp 99f
171: cmp subst_n(%rip),%rsi; jae 131f
    lea subst_kind(%rip),%rax; mov (%rax,%rsi,8),%rax; test %rax,%rax; jz 131f
    lea subst_aux(%rip),%rdx; mov (%rdx,%rsi,8),%rdx
    cmp $6,%rax; jne 172f; mov $12,%rax; jmp 99f
172: cmp $7,%rax; jne 1720f; mov $32,%rax; jmp 99f
1720: cmp $13,%rax; jne 1723f; mov $17,%rax; jmp 99f
1723: cmp $33,%rax; jne 1724f; mov $35,%rax; jmp 99f
1724: cmp $28,%rax; jne 1721f; mov $30,%rax; jmp 99f
1721: cmp $2,%rax; jne 1722f; mov $27,%rax; jmp 99f
1722: mov $5,%rax; jmp 99f
9:  cmpq $0,-16(%rbp); je 91f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov $9,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    xor %rcx,%rcx; xor %r8,%r8; call intern_type
    mov %rax,%rdx; mov $9,%rax; jmp 99f
91: mov $9,%rax; xor %edx,%edx; jmp 99f
10: cmpq $0,-16(%rbp); je 101f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call subst_type
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov $10,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -40(%rbp),%rcx; mov -48(%rbp),%r8; call intern_type
    mov %rax,%rdx; mov $10,%rax; jmp 99f
101: mov $10,%rax; xor %edx,%edx; jmp 99f
6:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call decl_entry_for
    cmpq $3,296(%rax); je subst_synth
    cmpq $2,296(%rax); jne 61f
    mov %rax,-24(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call type_has_param
    test %rax,%rax; jz 61f
    xor %rbx,%rbx
62: mov -24(%rbp),%rax; cmp 280(%rax),%rbx; jae 63f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov (%rcx),%rdi; mov 8(%rcx),%rsi; push %rbx; call subst_type; pop %rbx
    lea -96(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -128(%rbp),%rcx; mov %rdx,(%rcx,%rbx,8)
    inc %rbx; jmp 62b
63: mov -24(%rbp),%rax; mov 280(%rax),%rax; mov %rax,inst_n(%rip)
    xor %rbx,%rbx
64: cmp inst_n(%rip),%rbx; jae 65f
    lea -96(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -128(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 64b
65: xor %rdi,%rdi; cmpq $7,-8(%rbp); je 651f
    cmpq $31,-8(%rbp); je 651f; cmpq $32,-8(%rbp); jne 66f
651: mov $1,%rdi
66: mov -24(%rbp),%rax; mov 288(%rax),%rsi; call instantiate
    mov %rax,%rdx; mov -8(%rbp),%rax; jmp 99f
subst_synth: # HB4: synthetic tuple/slice generic elements
    cmpq $6,-8(%rbp); jne 61f
    mov %rax,-24(%rbp)
    cmpq $2,464(%rax); je subst_slice
    cmpq $3,464(%rax); jne subst_tuple
subst_slice:
    mov 464(%rax),%rax; mov %rax,-32(%rbp)
    mov -24(%rbp),%rax; mov 472(%rax),%rdi; mov 480(%rax),%rsi
    call subst_type
    mov %rax,lang_syn_ek(%rip); mov %rdx,lang_syn_ea(%rip)
    mov -32(%rbp),%rax; mov %rax,lang_syn_cat(%rip)
    movq $2,lang_syn_n(%rip)
    lea lang_syn_t(%rip),%rax; movq $1,(%rax); movq $1,8(%rax)
    lea lang_syn_a(%rip),%rax; movq $0,(%rax); movq $0,8(%rax)
    call lang_synth; mov %rax,%rdx; mov $6,%rax; jmp 99f
subst_tuple:
    cmpq $1,464(%rax); jne 61f
    xor %rbx,%rbx
subst_tloop:
    mov -24(%rbp),%rax; cmp 16(%rax),%rbx; jae subst_tdone
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmp $8,%rbx; jb subst_tmem; add $232,%rcx
subst_tmem:
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; push %rbx; call subst_type; pop %rbx
    lea -96(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -128(%rbp),%rcx; mov %rdx,(%rcx,%rbx,8)
    inc %rbx; jmp subst_tloop
subst_tdone:
    mov -24(%rbp),%rax; mov 16(%rax),%rax; mov %rax,lang_syn_n(%rip)
    movq $1,lang_syn_cat(%rip); movq $0,lang_syn_ek(%rip); movq $0,lang_syn_ea(%rip)
    xor %rbx,%rbx
subst_tfill:
    cmp lang_syn_n(%rip),%rbx; jae subst_tsynth
    lea -96(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea lang_syn_t(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -128(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea lang_syn_a(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp subst_tfill
subst_tsynth:
    call lang_synth; mov %rax,%rdx; mov $6,%rax; jmp 99f
61: mov -8(%rbp),%rax; mov -16(%rbp),%rdx
99: pop %rbx; leave; ret
subst_fn: # fn(P..)->R kind23: substitute placeholders inside sig
    mov -16(%rbp),%rdi; call sig_n; mov %rax,-136(%rbp)
    xor %rbx,%rbx
subst_fn_loop:
    cmp -136(%rbp),%rbx; jae subst_fn_ret
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_param; mov %rax,-144(%rbp)
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_paux; mov %rax,%rsi; mov -144(%rbp),%rdi
    push %rbx; call subst_type; pop %rbx
    lea -176(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -200(%rbp),%rcx; mov %rdx,(%rcx,%rbx,8)
    inc %rbx; jmp subst_fn_loop
subst_fn_ret:
    mov -16(%rbp),%rdi; call sig_ret; mov %rax,-144(%rbp)
    mov -16(%rbp),%rdi; call sig_retaux; mov %rax,%rsi; mov -144(%rbp),%rdi
    call subst_type; mov %rax,-152(%rbp); mov %rdx,-160(%rbp)
    mov -136(%rbp),%rax; mov %rax,sig_in_n(%rip)
    xor %rbx,%rbx
subst_fn_fill:
    cmp $3,%rbx; jae subst_fn_enc
    lea sig_in_kinds(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea sig_in_auxes(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    cmp -136(%rbp),%rbx; jae subst_fn_next
    lea -176(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea sig_in_kinds(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -200(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea sig_in_auxes(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
subst_fn_next:
    inc %rbx; jmp subst_fn_fill
subst_fn_enc:
    mov -152(%rbp),%rax; mov %rax,sig_in_ret(%rip)
    mov -160(%rbp),%rax; mov %rax,sig_in_retaux(%rip)
    call sig_encode; mov %rax,%rdx; mov $23,%rax; jmp 99b
instantiate: # rdi which rsi template idx, args inst_* -> rax decl idx
    push %rbp; mov %rsp,%rbp; sub $192,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    # dedup
    xor %rbx,%rbx
1:  cmpq $0,-8(%rbp); jne 11f; cmp structcount(%rip),%rbx; jae 2f; jmp 12f
11: cmp enumcount(%rip),%rbx; jae 2f
12: mov %rbx,%rax; cmpq $0,-8(%rbp); jne 13f; call struct_entry; jmp 14f
13: call enum_entry
14: cmpq $2,296(%rax); jne 19f
    mov -16(%rbp),%rcx; cmp %rcx,288(%rax); jne 19f
    mov inst_n(%rip),%rcx; cmp %rcx,280(%rax); jne 19f
    mov %rax,-24(%rbp); xor %r12,%r12
15: cmp inst_n(%rip),%r12; jae 16f
    mov -24(%rbp),%rax; lea 384(%rax),%rcx; mov %r12,%rdx; shl $4,%rdx; add %rdx,%rcx
    lea inst_kind(%rip),%rdx; mov (%rdx,%r12,8),%rdx; cmp %rdx,(%rcx); jne 19f
    lea inst_aux(%rip),%rdx; mov (%rdx,%r12,8),%rdx; cmp %rdx,8(%rcx); jne 19f
    inc %r12; jmp 15b
16: mov %rbx,%rax; jmp 99f
19: inc %rbx; jmp 1b
2:  cmpq $0,-8(%rbp); jne 21f
    mov structcount(%rip),%rbx; cmp $256,%rbx; jae die
    incq structcount(%rip); jmp 22f
21: mov enumcount(%rip),%rbx; cmp $256,%rbx; jae die
    incq enumcount(%rip)
22: mov %rbx,-32(%rbp)
    mov -16(%rbp),%rax; cmpq $0,-8(%rbp); jne 23f; call struct_entry; jmp 24f
23: call enum_entry
24: mov %rax,%rsi
    mov %rbx,%rax; cmpq $0,-8(%rbp); jne 25f; call struct_entry; jmp 26f
25: call enum_entry
26: mov %rax,-24(%rbp); mov %rax,%rdi; mov 456(%rsi),%rax; mov %rax,-48(%rbp)
    mov $224,%rcx; cld; rep movsq
    mov -24(%rbp),%rax; mov -48(%rbp),%rcx; mov %rcx,456(%rax)
    mov -24(%rbp),%rax
    movq $2,296(%rax); mov -16(%rbp),%rcx; mov %rcx,288(%rax)
    mov inst_n(%rip),%rcx; mov %rcx,280(%rax)
    movq $0,304(%rax); movq $0,312(%rax); movq $0,448(%rax)
    xor %rbx,%rbx
27: cmp inst_n(%rip),%rbx; jae 28f
    mov -24(%rbp),%rax; lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    lea inst_kind(%rip),%rdx; mov (%rdx,%rbx,8),%rdx; mov %rdx,(%rcx)
    lea inst_aux(%rip),%rdx; mov (%rdx,%rbx,8),%rdx; mov %rdx,8(%rcx)
    inc %rbx; jmp 27b
28: # save subst context, set to inst args, substitute members
    mov subst_n(%rip),%rax; mov %rax,-40(%rbp); xor %rbx,%rbx
281: cmp $4,%rbx; jae 282f
    lea subst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -80(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -112(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 281b
282: mov inst_n(%rip),%rax; mov %rax,subst_n(%rip); xor %rbx,%rbx
283: cmp $4,%rbx; jae 284f
    lea inst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea inst_aux(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 283b
284: xor %rbx,%rbx
29: mov -24(%rbp),%rax; cmp 16(%rax),%rbx; jae 30f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx; cmp $8,%rbx; jb .Lcl26m114; add $232,%rcx; .Lcl26m114:
    cmpq $0,16(%rcx); je 291f
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; push %rbx; call subst_type; pop %rbx
    mov -24(%rbp),%rcx; lea 24(%rcx),%rcx; mov %rbx,%rsi; shl $5,%rsi; add %rsi,%rcx; cmp $8,%rbx; jb .Lcl26m115; add $232,%rcx; .Lcl26m115:
    mov %rax,16(%rcx); mov %rdx,24(%rcx)
291: inc %rbx; jmp 29b
30: mov -40(%rbp),%rax; mov %rax,subst_n(%rip); xor %rbx,%rbx
301: cmp $4,%rbx; jae 302f
    lea -80(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -112(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 301b
302: mov -8(%rbp),%rdi; mov -32(%rbp),%rsi; call compute_decl_size
    mov -32(%rbp),%rax
99: pop %r12; pop %rbx; leave; ret
types_compat: # rdi expk rsi expa rdx actk rcx acta -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmpq $0,-8(%rbp); je 8f; cmpq $0,-24(%rbp); je 8f
    mov -8(%rbp),%rax; cmp -24(%rbp),%rax; je tc_same
    cmpq $49,-8(%rbp); je tc_gat_exp
    cmpq $49,-24(%rbp); je tc_gat_act
    cmpq $33,-8(%rbp); je tc_gat_exp
    # &mut T coerces to &T (drop(&mut self) calling &T helpers)
    cmpq $33,-8(%rbp); je tc_proj; cmpq $34,-8(%rbp); je tc_proj
    cmpq $35,-8(%rbp); je tc_proj
    cmpq $33,-24(%rbp); je 9f; cmpq $34,-24(%rbp); je 9f
    cmpq $35,-24(%rbp); je 9f
    cmpq $31,-8(%rbp); jne tc_m0; cmpq $32,-24(%rbp); je 6f; jmp 9f
tc_m0: cmpq $11,-8(%rbp); jne tc_m1; cmpq $12,-24(%rbp); je 6f; jmp 9f
tc_proj: mov -8(%rbp),%rax; cmp -24(%rbp),%rax; jne 9f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    cmp -40(%rbp),%rax; jne 9f; cmp -48(%rbp),%rdx; jne 9f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call tr_name_eq; pop %rbx; leave; ret
tc_gat_exp:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call subst_type
    cmp -8(%rbp),%rax; jne tc_gat_exp2
    cmp -16(%rbp),%rdx; jne tc_gat_exp2
    # deferred generic/Self projection: shape checked at instantiation
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    cmp $13,%rax; je 8f; cmp $18,%rax; je 8f; jmp 9f
tc_gat_exp2:
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    call types_compat; pop %rbx; leave; ret
tc_gat_act:
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call subst_type
    cmp -24(%rbp),%rax; jne tc_gat_act2
    cmp -32(%rbp),%rdx; jne tc_gat_act2
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    cmp $13,%rax; je 8f; cmp $18,%rax; je 8f; jmp 9f
tc_gat_act2:
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    mov -40(%rbp),%rdx; mov -48(%rbp),%rcx
    call types_compat; pop %rbx; leave; ret
tc_m1: cmpq $4,-8(%rbp); jne tc_m2; cmpq $5,-24(%rbp); je 8f; jmp 9f
tc_m2: cmpq $26,-8(%rbp); jne tc_m21; cmpq $27,-24(%rbp); je 8f; jmp 9f
tc_m21: cmpq $29,-8(%rbp); jne tc_m22; cmpq $30,-24(%rbp); je 8f; jmp 9f
tc_m22: cmpq $51,-8(%rbp); jne tc_m3; cmpq $52,-24(%rbp); jne 9f
    mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f; jmp 9f
tc_m3: cmpq $36,-8(%rbp); jne tc_m4; cmpq $37,-24(%rbp); jne 9f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    cmp -40(%rbp),%rax; jne 9f; cmp -48(%rbp),%rdx; je 8f; jmp 9f
tc_m4: cmpq $16,-8(%rbp); jne 9f; cmpq $17,-24(%rbp); jne 9f
    mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f; jmp 9f
tc_same:
    cmpq $9,-8(%rbp); je 91f; cmpq $10,-8(%rbp); je 92f
    cmpq $21,-8(%rbp); je 65f; cmpq $22,-8(%rbp); je 65f
    cmpq $23,-8(%rbp); je tc_fn; cmpq $24,-8(%rbp); je 65f
    cmpq $25,-8(%rbp); je 65f
    cmpq $6,-8(%rbp); je 6f; cmpq $7,-8(%rbp); je 6f
    cmpq $11,-8(%rbp); je 6f; cmpq $12,-8(%rbp); je 6f
    cmpq $31,-8(%rbp); je 6f; cmpq $32,-8(%rbp); je 6f
    cmpq $36,-8(%rbp); je 65f; cmpq $37,-8(%rbp); je 65f
    cmpq $3,-8(%rbp); je 65f; cmpq $51,-8(%rbp); je 65f; cmpq $52,-8(%rbp); je 65f
    jmp 8f
65: mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f; jmp 9f
6:  mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call decl_entry_for; mov %rax,-40(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call decl_entry_for; mov %rax,-48(%rbp)
    # HB4: synthetic tuple/slice compares elementwise
    mov -40(%rbp),%rax; cmpq $3,296(%rax); jne tc_nonsynth
    mov -48(%rbp),%rax; cmpq $3,296(%rax); jne 9f
    mov -40(%rbp),%rax; mov 464(%rax),%rax
    mov -48(%rbp),%rcx; cmp %rax,464(%rcx); jne 9f
    cmpq $2,464(%rcx); je tc_syn_slice
    cmpq $3,464(%rcx); jne tc_syn_tuple
tc_syn_slice:
    mov -40(%rbp),%rax; mov 472(%rax),%rdi; mov 480(%rax),%rsi
    mov -48(%rbp),%rax; mov 472(%rax),%rdx; mov 480(%rax),%rcx
    call types_compat; pop %rbx; leave; ret
tc_syn_tuple:
    cmpq $1,464(%rcx); jne 9f
    mov -40(%rbp),%rax; mov 16(%rax),%rax
    mov -48(%rbp),%rcx; cmp %rax,16(%rcx); jne 9f
    xor %rbx,%rbx
tc_syn_loop:
    mov -40(%rbp),%rax; cmp 16(%rax),%rbx; jae 8f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmp $8,%rbx; jb tc_syn_mem; add $232,%rcx
tc_syn_mem:
    mov 16(%rcx),%rax; mov %rax,-56(%rbp); mov 24(%rcx),%rax; mov %rax,-64(%rbp)
    mov -48(%rbp),%rax; lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmp $8,%rbx; jb tc_syn_mem2; add $232,%rcx
tc_syn_mem2:
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi; mov 16(%rcx),%rdx; mov 24(%rcx),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz 9f
    inc %rbx; jmp tc_syn_loop
tc_nonsynth:
    mov -48(%rbp),%rax
    cmpq $1,296(%rax); jne 61f
    mov -40(%rbp),%rax; mov 288(%rax),%rax; cmp -32(%rbp),%rax; je 8f
61: mov -40(%rbp),%rax; cmpq $1,296(%rax); jne tc_sa
    mov -48(%rbp),%rax; mov 288(%rax),%rax; cmp -16(%rbp),%rax; je 8f; jmp 9f
tc_sa: # both instantiated same template: compare decl args
    mov -40(%rbp),%rax; cmpq $2,296(%rax); jne 9f
    mov -48(%rbp),%rax; cmpq $2,296(%rax); jne 9f
    mov -40(%rbp),%rax; mov 288(%rax),%rax
    mov -48(%rbp),%rcx; cmp 288(%rcx),%rax; jne 9f
    mov -40(%rbp),%rax; mov 280(%rax),%rax
    mov -48(%rbp),%rcx; cmp 280(%rcx),%rax; jne 9f
    movq $0,-56(%rbp)
tc_sa_loop:
    mov -40(%rbp),%rax; mov 280(%rax),%rax; cmp -56(%rbp),%rax; jbe 8f
    mov -40(%rbp),%rax; lea 384(%rax),%rcx; mov -56(%rbp),%rdx; shl $4,%rdx; add %rdx,%rcx
    mov (%rcx),%rdi; mov 8(%rcx),%rsi
    push %rdi; push %rsi; call subst_type; pop %rsi; pop %rdi
    cmp $13,%rax; je tc_sa_next
    mov %rax,-64(%rbp); mov %rdx,-72(%rbp)
    mov -48(%rbp),%rax; lea 384(%rax),%rcx; mov -56(%rbp),%rdx; shl $4,%rdx; add %rdx,%rcx
    mov -64(%rbp),%rdi; mov -72(%rbp),%rsi; mov (%rcx),%rdx; mov 8(%rcx),%rcx
    call types_compat; test %rax,%rax; jz 9f
tc_sa_next:
    incq -56(%rbp); jmp tc_sa_loop
91: cmpq $0,-16(%rbp); je 8f; cmpq $0,-32(%rbp); je 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call types_compat; pop %rbx; leave; ret
92: cmpq $0,-16(%rbp); je 8f; cmpq $0,-32(%rbp); je 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call types_compat; test %rax,%rax; jz 9f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call types_compat; pop %rbx; leave; ret
tc_fn: # fn sig compat: params + ret, placeholders resolve/defer
    mov -16(%rbp),%rdi; call sig_n; mov %rax,-40(%rbp)
    mov -32(%rbp),%rdi; call sig_n; cmp -40(%rbp),%rax; jne 9f
    xor %rbx,%rbx
tc_fn_loop:
    cmp -40(%rbp),%rbx; jae tc_fn_ret
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_param; mov %rax,-48(%rbp)
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_paux; mov %rax,-56(%rbp)
    mov -32(%rbp),%rdi; mov %rbx,%rsi; call sig_param; mov %rax,-64(%rbp)
    mov -32(%rbp),%rdi; mov %rbx,%rsi; call sig_paux; mov %rax,-72(%rbp)
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call subst_type
    cmp $13,%rax; je tc_fn_next
    mov %rax,%rdi; mov %rdx,%rsi; mov -64(%rbp),%rdx; mov -72(%rbp),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz 9f
tc_fn_next:
    inc %rbx; jmp tc_fn_loop
tc_fn_ret:
    mov -16(%rbp),%rdi; call sig_ret; mov %rax,-48(%rbp)
    mov -16(%rbp),%rdi; call sig_retaux; mov %rax,-56(%rbp)
    mov -32(%rbp),%rdi; call sig_ret; mov %rax,-64(%rbp)
    mov -32(%rbp),%rdi; call sig_retaux; mov %rax,-72(%rbp)
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call subst_type
    cmp $13,%rax; je 8f
    mov %rax,%rdi; mov %rdx,%rsi; mov -64(%rbp),%rdx; mov -72(%rbp),%rcx
    call types_compat; pop %rbx; leave; ret
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
unify_type: # rdi patk rsi pata rdx actk rcx acta -> rax 1/0 (subst slots)
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmpq $13,-8(%rbp); je 13f
    cmpq $16,-8(%rbp); je 161f; cmpq $17,-8(%rbp); je 171f
    cmpq $33,-8(%rbp); je 33f; cmpq $34,-8(%rbp); je 33f
    cmpq $35,-8(%rbp); je 33f
    cmpq $0,-24(%rbp); je 8f; cmpq $0,-8(%rbp); je 8f
    # &mut actual unifies with & pattern (same aux checked below)
    cmpq $11,-8(%rbp); jne 201f; cmpq $12,-24(%rbp); jne 201f
    movq $11,-24(%rbp); jmp 202f
201: cmpq $31,-8(%rbp); jne 203f; cmpq $32,-24(%rbp); jne 203f
    movq $31,-24(%rbp); jmp 202f
203: cmpq $4,-8(%rbp); jne 204f; cmpq $5,-24(%rbp); jne 204f
    movq $4,-24(%rbp); jmp 202f
204: cmpq $26,-8(%rbp); jne 205f; cmpq $27,-24(%rbp); jne 205f
    movq $26,-24(%rbp); jmp 202f
205: cmpq $29,-8(%rbp); jne 206f; cmpq $30,-24(%rbp); jne 206f
    movq $29,-24(%rbp); jmp 202f
206: cmpq $36,-8(%rbp); jne 202f; cmpq $37,-24(%rbp); jne 202f
    cmpq $51,-8(%rbp); jne 207f; cmpq $52,-24(%rbp); jne 207f; movq $51,-24(%rbp); jmp 202f
207:
    movq $36,-24(%rbp)
202:
    mov -8(%rbp),%rax; cmp -24(%rbp),%rax; jne 9f
    cmpq $9,-8(%rbp); je 91f; cmpq $10,-8(%rbp); je 92f
    cmpq $21,-8(%rbp); je 65f; cmpq $22,-8(%rbp); je 65f
    cmpq $23,-8(%rbp); je unify_fn; cmpq $24,-8(%rbp); je 65f
    cmpq $25,-8(%rbp); je 65f
    cmpq $6,-8(%rbp); je 6f; cmpq $7,-8(%rbp); je 6f
    cmpq $11,-8(%rbp); je 6f; cmpq $12,-8(%rbp); je 6f
    cmpq $31,-8(%rbp); je 6f; cmpq $32,-8(%rbp); je 6f
    cmpq $36,-8(%rbp); je unify_ptr; cmpq $37,-8(%rbp); je unify_ptr
    cmpq $3,-8(%rbp); je unify_arr; cmpq $51,-8(%rbp); je unify_arr; cmpq $52,-8(%rbp); je unify_arr
    jmp 8f
65: mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f; jmp 9f
unify_arr:
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call unify_type; test %rax,%rax; jz 9f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; mov %rax,-40(%rbp)
    mov -32(%rbp),%rdi; mov $1,%rsi; call pool_arg; mov %rax,-48(%rbp)
    cmpq $0,-40(%rbp); jge 241f
    mov -40(%rbp),%rcx; neg %rcx; dec %rcx; cmp $4,%rcx; jae 9f
    lea subst_kind(%rip),%rax; cmpq $50,(%rax,%rcx,8); jne 242f
    lea subst_aux(%rip),%rax; cmpq $0,(%rax,%rcx,8); jne 243f
    mov -48(%rbp),%rdx; mov %rdx,(%rax,%rcx,8); jmp 8f
243: mov (%rax,%rcx,8),%rax; cmp -48(%rbp),%rax; je 8f; jmp 9f
242: cmpq $0,(%rax,%rcx,8); jne 9f
    movq $50,(%rax,%rcx,8); lea subst_aux(%rip),%rax; mov -48(%rbp),%rdx; mov %rdx,(%rax,%rcx,8); jmp 8f
241: mov -40(%rbp),%rax; cmp -48(%rbp),%rax; je 8f; jmp 9f
unify_ptr: # recurse pointee (pattern may be *mut T / *const T)
    cmpq $0,-16(%rbp); je 8f; cmpq $0,-32(%rbp); je 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call unify_type; pop %rbx; leave; ret
13: mov -16(%rbp),%rcx; cmp $4,%rcx; jae 9f
    lea subst_kind(%rip),%rax; cmpq $0,(%rax,%rcx,8); jne 131f
    mov -24(%rbp),%rax; lea subst_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    mov -32(%rbp),%rax; lea subst_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    jmp 8f
161: cmpq $11,-24(%rbp); je 162f; cmpq $12,-24(%rbp); je 162f
    cmpq $4,-24(%rbp); je 163f; cmpq $5,-24(%rbp); je 163f
    cmpq $26,-24(%rbp); je 164f; cmpq $27,-24(%rbp); je 164f
    cmpq $29,-24(%rbp); je 165f; cmpq $30,-24(%rbp); je 165f
    cmpq $31,-24(%rbp); je 166f; cmpq $32,-24(%rbp); je 166f; jmp 9f
162: movq $6,-24(%rbp); jmp 13b
163: movq $1,-24(%rbp); movq $0,-32(%rbp); jmp 13b
164: movq $2,-24(%rbp); movq $0,-32(%rbp); jmp 13b
165: movq $28,-24(%rbp); movq $0,-32(%rbp); jmp 13b
166: movq $7,-24(%rbp); jmp 13b
171: cmpq $12,-24(%rbp); je 162b
    cmpq $5,-24(%rbp); je 163b; cmpq $27,-24(%rbp); je 164b
    cmpq $30,-24(%rbp); je 165b; cmpq $32,-24(%rbp); je 166b; jmp 9f
34: mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; cmp $1,%rax; jl 341f; jmp 99f
341: mov $1,%rax; jmp 99f
33: mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call subst_type
    cmp $33,%rax; je 9f; cmp $34,%rax; je 9f; cmp $35,%rax; je 9f
    mov %rax,%rdi; mov %rdx,%rsi
    mov -24(%rbp),%rdx; mov -32(%rbp),%rcx; call unify_type
    pop %rbx; leave; ret
131: lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rdi
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rsi
    mov -24(%rbp),%rdx; mov -32(%rbp),%rcx; call types_compat
    test %rax,%rax; jnz 8f; jmp 9f
91: cmpq $0,-16(%rbp); je 8f; cmpq $0,-32(%rbp); je 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call unify_type; leave; ret
92: cmpq $0,-16(%rbp); je 8f; cmpq $0,-32(%rbp); je 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call unify_type; test %rax,%rax; jz 9f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call unify_type; leave; ret
6:  mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call decl_entry_for; mov %rax,-40(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call decl_entry_for; mov %rax,-48(%rbp)
    # HB4: synthetic tuple/slice pattern unifies elementwise
    mov -40(%rbp),%rax; cmpq $3,296(%rax); jne unify_nonsynth
    mov -48(%rbp),%rax; cmpq $3,296(%rax); jne 9f
    mov -40(%rbp),%rax; mov 464(%rax),%rax
    mov -48(%rbp),%rcx; cmp %rax,464(%rcx); jne 9f
    cmpq $2,464(%rcx); je unify_slice
    cmpq $3,464(%rcx); jne unify_tuple
unify_slice:
    mov -40(%rbp),%rax; mov 472(%rax),%rdi; mov 480(%rax),%rsi
    mov -48(%rbp),%rax; mov 472(%rax),%rdx; mov 480(%rax),%rcx
    call unify_type; pop %rbx; leave; ret
unify_tuple:
    cmpq $1,464(%rcx); jne 9f
    mov -40(%rbp),%rax; mov 16(%rax),%rax
    mov -48(%rbp),%rcx; cmp %rax,16(%rcx); jne 9f
    xor %rbx,%rbx
unify_tloop:
    mov -40(%rbp),%rax; cmp 16(%rax),%rbx; jae 8f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmp $8,%rbx; jb unify_tmem; add $232,%rcx
unify_tmem:
    mov 16(%rcx),%rax; mov %rax,-56(%rbp); mov 24(%rcx),%rax; mov %rax,-64(%rbp)
    mov -48(%rbp),%rax; lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmp $8,%rbx; jb unify_tmem2; add $232,%rcx
unify_tmem2:
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi; mov 16(%rcx),%rdx; mov 24(%rcx),%rcx
    push %rbx; call unify_type; pop %rbx; test %rax,%rax; jz 9f
    inc %rbx; jmp unify_tloop
unify_nonsynth:
    mov -48(%rbp),%rax
    cmpq $1,296(%rax); jne 61f
    mov -40(%rbp),%rax; mov 288(%rax),%rax; cmp -32(%rbp),%rax; je 8f; jmp 9f
61: mov -40(%rbp),%rax; cmpq $1,296(%rax); jne 62f
    mov -48(%rbp),%rax; cmpq $2,296(%rax); jne 9f
    mov 288(%rax),%rax; cmp -16(%rbp),%rax; jne 9f
    xor %rbx,%rbx
611: mov -48(%rbp),%rax; cmp 280(%rax),%rbx; jae 8f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov $13,%rdi; mov %rbx,%rsi; mov (%rcx),%rdx; mov 8(%rcx),%rcx
    push %rbx; call unify_type; pop %rbx; test %rax,%rax; jz 9f
    inc %rbx; jmp 611b
62: mov -40(%rbp),%rax; cmpq $2,296(%rax); jne 9f
    mov -48(%rbp),%rax; cmpq $2,296(%rax); jne 9f
    mov -40(%rbp),%rax; mov 288(%rax),%rax
    mov -48(%rbp),%rcx; cmp %rax,288(%rcx); jne 9f
    xor %rbx,%rbx
621: mov -40(%rbp),%rax; cmp 280(%rax),%rbx; jae 8f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov (%rcx),%rax; mov %rax,-56(%rbp); mov 8(%rcx),%rax; mov %rax,-64(%rbp)
    mov -48(%rbp),%rax; lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi; mov (%rcx),%rdx; mov 8(%rcx),%rcx
    push %rbx; call unify_type; pop %rbx; test %rax,%rax; jz 9f
    inc %rbx; jmp 621b
unify_fn: # fn sig pattern vs actual: unify params + ret (binds slots)
    mov -16(%rbp),%rdi; call sig_n; mov %rax,-40(%rbp)
    mov -32(%rbp),%rdi; call sig_n; cmp -40(%rbp),%rax; jne unify_fn_fail
    xor %rbx,%rbx
unify_fn_loop:
    cmp -40(%rbp),%rbx; jae unify_fn_ret
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_param; mov %rax,-48(%rbp)
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_paux; mov %rax,-56(%rbp)
    mov -32(%rbp),%rdi; mov %rbx,%rsi; call sig_param; mov %rax,-64(%rbp)
    mov -32(%rbp),%rdi; mov %rbx,%rsi; call sig_paux; mov %rax,%rcx
    mov -64(%rbp),%rdx; mov -48(%rbp),%rdi; mov -56(%rbp),%rsi
    push %rbx; call unify_type; pop %rbx; test %rax,%rax; jz unify_fn_fail
    inc %rbx; jmp unify_fn_loop
unify_fn_ret:
    mov -16(%rbp),%rdi; call sig_ret; mov %rax,-48(%rbp)
    mov -16(%rbp),%rdi; call sig_retaux; mov %rax,-56(%rbp)
    mov -32(%rbp),%rdi; call sig_ret; mov %rax,-64(%rbp)
    mov -32(%rbp),%rdi; call sig_retaux; mov %rax,%rcx
    mov -64(%rbp),%rdx; mov -48(%rbp),%rdi; mov -56(%rbp),%rsi
    call unify_type; pop %rbx; leave; ret
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
unify_fn_fail: xor %eax,%eax; pop %rbx; leave; ret
dyn_coerce: # rdi exp kind(21/22) rsi tidx rdx tk rcx taux; %rax=data ptr
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    mov %rsi,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    call tr_impl_exists; test %rax,%rax; jz die_trait
    xor %rbx,%rbx
1:  cmp vt_count(%rip),%rbx; jae 2f
    lea vt_table(%rip),%rax; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rax
    mov -16(%rbp),%rcx; cmp %rcx,(%rax); jne 3f
    mov -24(%rbp),%rcx; cmp %rcx,8(%rax); jne 3f
    mov -32(%rbp),%rcx; cmp %rcx,16(%rax); je 4f
3:  inc %rbx; jmp 1b
2:  cmpq $64,vt_count(%rip); jae die
    lea vt_table(%rip),%rax; mov vt_count(%rip),%rcx; shl $5,%rcx; add %rcx,%rax
    mov -16(%rbp),%rcx; mov %rcx,(%rax)
    mov -24(%rbp),%rcx; mov %rcx,8(%rax)
    mov -32(%rbp),%rcx; mov %rcx,16(%rax)
    incq vt_count(%rip)
4:  lea s_lea_vt(%rip),%rsi; call emits
    mov -16(%rbp),%rax; call emitnum
    lea s_us(%rip),%rsi; call emits
    mov -24(%rbp),%rax; call emitnum
    lea s_us(%rip),%rsi; call emits
    mov -32(%rbp),%rax; call emitnum
    lea s_rip_rdx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -16(%rbp),%rax; mov %rax,expr_aux(%rip)
    pop %rbx; leave; ret
check_expr_typed: # rdi kind rsi aux vs expr_type/expr_aux
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmpq $21,-8(%rbp); jne 1f
    cmpq $22,expr_type(%rip); jne 2f
    mov expr_aux(%rip),%rax; cmp -16(%rbp),%rax; jne 2f
    movq $21,expr_type(%rip); jmp 9f
2:  cmpq $11,expr_type(%rip); jne 21f
    mov $21,%rdi; mov -16(%rbp),%rsi; mov $6,%rdx; mov expr_aux(%rip),%rcx
    call dyn_coerce; jmp 9f
21: cmpq $31,expr_type(%rip); jne 22f
    mov $21,%rdi; mov -16(%rbp),%rsi; mov $7,%rdx; mov expr_aux(%rip),%rcx
    call dyn_coerce; jmp 9f
22: cmpq $26,expr_type(%rip); jne 23f
    mov $21,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
23: cmpq $29,expr_type(%rip); jne 3f
    mov $21,%rdi; mov -16(%rbp),%rsi; mov $28,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
3:  cmpq $4,expr_type(%rip); jne 9f
    mov $21,%rdi; mov -16(%rbp),%rsi; mov $1,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
1:  cmpq $22,-8(%rbp); jne 9f
    cmpq $12,expr_type(%rip); jne 41f
    mov $22,%rdi; mov -16(%rbp),%rsi; mov $6,%rdx; mov expr_aux(%rip),%rcx
    call dyn_coerce; jmp 9f
41: cmpq $32,expr_type(%rip); jne 42f
    mov $22,%rdi; mov -16(%rbp),%rsi; mov $7,%rdx; mov expr_aux(%rip),%rcx
    call dyn_coerce; jmp 9f
42: cmpq $27,expr_type(%rip); jne 43f
    mov $22,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
43: cmpq $30,expr_type(%rip); jne 4f
    mov $22,%rdi; mov -16(%rbp),%rsi; mov $28,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
4:  cmpq $5,expr_type(%rip); jne 9f
    mov $22,%rdi; mov -16(%rbp),%rsi; mov $1,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
9:  # literal coercion + &mut [T] -> &[T]
    cmpq $38,-8(%rbp); jb cet_slice; cmpq $47,-8(%rbp); ja cet_f32
    cmpq $1,expr_type(%rip); jne cet_slice
    cmpq $1,lang_lit(%rip); jne cet_slice
    mov -8(%rbp),%rdi; mov lang_litval(%rip),%rsi; call lang_lit_ok
    test %rax,%rax; jz die_type
    mov -8(%rbp),%rax; mov %rax,expr_type(%rip); jmp cet_go
cet_f32:
    cmpq $48,-8(%rbp); jne cet_slice
    cmpq $28,expr_type(%rip); jne cet_slice
    cmpq $2,lang_lit(%rip); jne cet_slice
    mov $48,%rdi; call lang_emit_trunc
    movq $48,expr_type(%rip); jmp cet_go
cet_slice:
    cmpq $6,-8(%rbp); jne cet_go
    cmpq $6,expr_type(%rip); jne cet_go
    mov $6,%rdi; mov -16(%rbp),%rsi; call lang_cat
    cmp $2,%rax; jne cet_go
    mov $6,%rdi; mov expr_aux(%rip),%rsi; call lang_cat
    cmp $3,%rax; jne cet_go
    mov -16(%rbp),%rax; call struct_entry
    mov 472(%rax),%rcx; mov 480(%rax),%rdx
    push %rcx; push %rdx
    mov expr_aux(%rip),%rax; call struct_entry
    pop %rdx; pop %rcx
    cmp %rcx,472(%rax); jne cet_go; cmp %rdx,480(%rax); jne cet_go
    mov -16(%rbp),%rax; mov %rax,expr_aux(%rip)
cet_go:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    mov expr_type(%rip),%rdx; mov expr_aux(%rip),%rcx
    call types_compat; test %rax,%rax; jz die_type
    mov -8(%rbp),%rax; mov -16(%rbp),%rdi; call type_size; mov %rax,-24(%rbp)
    mov expr_type(%rip),%rax; mov expr_aux(%rip),%rdi; call type_size
    cmp -24(%rbp),%rax; jne die_type
    leave; ret
parse_decl: # rdi 13 struct / 14 enum
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); call acceptkw; test %rax,%rax; jz die
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
    call kwid; call kw_name_ok; test %rax,%rax; jnz die
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    cmpq $13,-8(%rbp); je 1f
    mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_enum; cmp $0,%rax; jge die
    mov enumcount(%rip),%rax; cmp $256,%rax; jae die; mov %rax,-32(%rbp)
    call enum_entry; mov %rax,-40(%rbp); incq enumcount(%rip); jmp 2f
1:  mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_struct; cmp $0,%rax; jge die
    mov structcount(%rip),%rax; cmp $256,%rax; jae die; mov %rax,-32(%rbp)
    call struct_entry; mov %rax,-40(%rbp); incq structcount(%rip)
2:  mov -16(%rbp),%rdi; call origin_at; shl $32,%rax
    mov -40(%rbp),%rcx; mov %rax,456(%rcx)
    mov -40(%rbp),%rax; mov -16(%rbp),%rcx; mov %rcx,(%rax)
    mov -24(%rbp),%rcx; mov %rcx,8(%rax); movq $0,16(%rax)
    movq $0,280(%rax); movq $-1,288(%rax); movq $0,296(%rax)
    movq $0,304(%rax); movq $0,312(%rax); movq $0,448(%rax)
    movq $0,1664(%rax)
    movq $0,-48(%rbp); movq $0,-88(%rbp)
    mov $60,%rdi; call acceptc; test %rax,%rax; jz 21f
20: call peekc; cmp $39,%rax; jne 201f
    cmpq $2,-88(%rbp); jae die_lifetime
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rax,-56(%rbp); mov %rdx,-64(%rbp); add %rdx,pos(%rip)
    xor %rcx,%rcx; cmpq $13,-8(%rbp); je 202f; mov $1,%rcx
202: mov %rcx,%rax; shl $7,%rax; add -32(%rbp),%rax
    shl $1,%rax; add -88(%rbp),%rax
    lea lang_decl_lt_ptr(%rip),%rcx; mov -56(%rbp),%rdx
    mov %rdx,(%rcx,%rax,8)
    lea lang_decl_lt_len(%rip),%rcx; mov -64(%rbp),%rdx
    mov %rdx,(%rcx,%rax,8)
    incq -88(%rbp)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 203f
    mov $39,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rdx,%rcx; mov %rax,%rdx
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi
    mov %rax,%rdx; add %rcx,pos(%rip)
    call lang_lt_add
203: mov $44,%rdi; call acceptc; test %rax,%rax; jnz 20b
    mov $62,%rdi; call expectc; jmp 21f
201: cmpq $4,-48(%rbp); jae die
    mov $79,%rdi; call acceptkw; mov %rax,-96(%rbp) # const param flag (lt count is -88)
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-56(%rbp); mov %rdx,-64(%rbp); call kwid; call kw_name_ok; test %rax,%rax; jnz die
    mov -64(%rbp),%rax; add %rax,pos(%rip)
    mov -40(%rbp),%rax; lea 320(%rax),%rcx; mov -48(%rbp),%rdx; shl $4,%rdx; add %rdx,%rcx
    mov -56(%rbp),%rax; mov %rax,(%rcx); mov -64(%rbp),%rax; mov %rax,8(%rcx)
    incq -48(%rbp)
    cmpq $0,-96(%rbp); je 201f
    mov $58,%rdi; call expectc; call parse_type; cmp $1,%rax; jne die_type
    mov -48(%rbp),%rcx; dec %rcx; mov $1,%rax; shl %cl,%rax; shl $48,%rax
    mov -40(%rbp),%rcx; or %rax,456(%rcx)
    mov -48(%rbp),%rcx; dec %rcx; lea subst_kind(%rip),%rax; movq $50,(%rax,%rcx,8)
    lea subst_aux(%rip),%rax; movq $0,(%rax,%rcx,8)
201:
    mov $44,%rdi; call acceptc; test %rax,%rax; jnz 20b
    mov $62,%rdi; call expectc
21: mov -40(%rbp),%rax; mov -48(%rbp),%rcx; mov %rcx,280(%rax)
    cmpq $0,-48(%rbp); je 2110f
    mov -40(%rbp),%rax; movq $1,296(%rax)
2110: xor %rcx,%rcx; cmpq $13,-8(%rbp); je 2111f; mov $1,%rcx
2111: mov %rcx,%rax; shl $7,%rax; add -32(%rbp),%rax
    lea lang_decl_lt_tab(%rip),%rcx; mov -88(%rbp),%rdx
    mov %rdx,(%rcx,%rax,8)
    # generic param context for member types
    mov gp_n(%rip),%rax; mov %rax,-72(%rbp)
    mov -48(%rbp),%rax; mov %rax,gp_n(%rip); movq $0,gp_concrete(%rip)
    xor %rbx,%rbx
211: cmp -48(%rbp),%rbx; jae 212f
    mov -40(%rbp),%rax; lea 320(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov (%rcx),%rax; lea gp_ptrs(%rip),%rdx; mov %rax,(%rdx,%rbx,8)
    mov 8(%rcx),%rax; lea gp_lens(%rip),%rdx; mov %rax,(%rdx,%rbx,8)
    inc %rbx; jmp 211b
212: mov $123,%rdi; call expectc; xor %rbx,%rbx
3:  mov $125,%rdi; call acceptc; test %rax,%rax; jnz 9f
    cmp $32,%rbx; jae die_fields
    mov $73,%rdi; call acceptkw; mov %rax,-80(%rbp)
    test %rax,%rax; jz 31f; cmpq $13,-8(%rbp); jne die
31: mov $138,%rdi; call acceptkw; mov %rax,-96(%rbp)
    test %rax,%rax; jz 32f; cmpq $13,-8(%rbp); jne die
32: call peekident; test %rdx,%rdx; jz die
    mov %rax,-56(%rbp); mov %rdx,-64(%rbp)
    push %rbx; call kwid; pop %rbx; call kw_name_ok; test %rax,%rax; jnz die
    mov -64(%rbp),%rax; add %rax,pos(%rip)
    mov -40(%rbp),%rax; lea 24(%rax),%rsi; mov %rbx,%rax; shl $5,%rax; add %rax,%rsi; cmp $8,%rbx; jb .Lcl26m116; add $232,%rsi; .Lcl26m116:
    mov -56(%rbp),%rax; mov %rax,(%rsi)
    mov -64(%rbp),%rax; mov %rax,8(%rsi); movq $0,16(%rsi); movq $0,24(%rsi)
    cmpq $13,-8(%rbp); je 4f
    mov $40,%rdi; call acceptc; test %rax,%rax; jz 5f
    push %rbx; call parse_type; pop %rbx
    push %rax; push %rbx; call valid_member_kind; test %rax,%rax; jz die_type
    pop %rbx; pop %rax
    mov -40(%rbp),%rcx; lea 24(%rcx),%rsi; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rsi; cmp $8,%rbx; jb .Lcl26m117; add $232,%rsi; .Lcl26m117:
    mov %rax,16(%rsi); mov parsed_aux(%rip),%rax; mov %rax,24(%rsi)
    mov $1,%rdi; mov -32(%rbp),%rsi; mov %rbx,%rdx
    push %rbx; call lang_member_lt_store; pop %rbx
    mov $41,%rdi; call expectc; jmp 5f
4:  mov $58,%rdi; call expectc
    push %rbx; call parse_type; pop %rbx
    push %rax; push %rbx; call valid_member_kind; test %rax,%rax; jz die_type
    pop %rbx; pop %rax
    mov -40(%rbp),%rcx; lea 24(%rcx),%rsi; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rsi; cmp $8,%rbx; jb .Lcl26m118; add $232,%rsi; .Lcl26m118:
    mov %rax,16(%rsi); mov parsed_aux(%rip),%rax; mov %rax,24(%rsi)
    xor %rdi,%rdi; mov -32(%rbp),%rsi; mov %rbx,%rdx
    push %rbx; call lang_member_lt_store; pop %rbx
5:  cmpq $0,-80(%rbp); je 51f
    mov $1,%rax; mov %rbx,%rcx
52: test %rcx,%rcx; jz 53f; shl $1,%rax; dec %rcx; jmp 52b
53: mov -40(%rbp),%rcx; or %rax,456(%rcx)
51: cmpq $0,-96(%rbp); je 54f
    mov $1,%rax; mov %rbx,%rcx
55: test %rcx,%rcx; jz 56f; shl $1,%rax; dec %rcx; jmp 55b
56: mov -40(%rbp),%rcx; or %rax,1664(%rcx)
54: inc %rbx; mov -40(%rbp),%rax; mov %rbx,16(%rax)
    mov $44,%rdi; call acceptc; jmp 3b
9:  test %rbx,%rbx; jz die
    mov -72(%rbp),%rax; mov %rax,gp_n(%rip)
    xor %rdi,%rdi; cmpq $13,-8(%rbp); je 91f; mov $1,%rdi
91: mov -32(%rbp),%rsi; call compute_decl_size
    pop %rbx; leave; ret
emit_slot_stack: # rax slot -> -(slot+1)*8(%rbp) text
    push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax
    inc %rax; imul $8,%rax; call emitnum; lea s_rbp(%rip),%rsi; jmp emits
emit_lea_slot: # rax slot -> lea -(slot+1)*8(%rbp),%rax
    push %rax; lea s_lea_minus(%rip),%rsi; call emits; pop %rax
    inc %rax; imul $8,%rax; call emitnum; lea s_rbp_rax(%rip),%rsi; jmp emits
alloc_temp: # rdi words -> rax base slot
    mov nextslot(%rip),%rax; cmp $7,%rax; jae 1f; mov $7,%rax
1:  lea (%rax,%rdi),%rcx; mov %rcx,nextslot(%rip)
    dec %rcx; cmp maxslot(%rip),%rcx; jbe 2f; mov %rcx,maxslot(%rip)
2:  movq $1,force_frame(%rip); ret
emit_copy_words_slots: # rdi word0 slot rsi count; runtime %rax=src ptr
    # overlap-safe: push all source words, then pop into dest slots
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
    lea s_push(%rip),%rsi; call emits
1:  cmp -16(%rbp),%rbx; jae 2f
    lea s_mov_off_rax_rcx(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum; lea s_rax_rcx_end(%rip),%rsi; call emits
    lea s_push_rcx(%rip),%rsi; call emits
    inc %rbx; jmp 1b
2:  mov -16(%rbp),%rbx
3:  test %rbx,%rbx; jz 9f; dec %rbx
    lea s_pop_rax(%rip),%rsi; call emits
    lea s_movstore2(%rip),%rsi; call emits
    mov -8(%rbp),%rax; sub %rbx,%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    jmp 3b
9:  lea s_pop_rax(%rip),%rsi; call emits
    pop %rbx; leave; ret
emit_store_typed_word0: # rdi word0 slot rsi kind rdx aux; value %rax/%rdx
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rsi,%rax; mov %rdx,%rdi; call type_size; mov %rax,-32(%rbp)
    cmpq $6,-16(%rbp); je 6f
    cmpq $7,-16(%rbp); je 7f; cmpq $9,-16(%rbp); je 7f
    cmpq $10,-16(%rbp); je 7f; cmpq $8,-16(%rbp); je 7f
    cmpq $21,-16(%rbp); je 7f; cmpq $22,-16(%rbp); je 7f
    cmpq $23,-16(%rbp); je 7f; cmpq $24,-16(%rbp); je 7f
    cmpq $25,-16(%rbp); je 7f
    lea s_movstore2(%rip),%rsi; call emits
    mov -8(%rbp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    leave; ret
6:  mov -8(%rbp),%rdi; mov -32(%rbp),%rsi; call emit_copy_words_slots
    leave; ret
7:  lea s_mov_rdx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; sub -32(%rbp),%rax; inc %rax; call emit_slot_stack
    lea s_nl(%rip),%rsi; call emits
    cmpq $2,-32(%rbp); jne 71f
    lea s_movstore2(%rip),%rsi; call emits
    mov -8(%rbp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    leave; ret
71: mov -8(%rbp),%rdi; mov -32(%rbp),%rsi; dec %rsi
    call emit_copy_words_slots; leave; ret
emit_store_typed: # rax slot, rcx kind, rdi aux (old interface)
    cmp $6,%rcx; je 1f; cmp $7,%rcx; je 1f; cmp $8,%rcx; je 1f
    cmp $9,%rcx; je 1f; cmp $10,%rcx; je 1f
    cmp $21,%rcx; je 1f; cmp $22,%rcx; je 1f
    cmp $23,%rcx; je 1f; cmp $24,%rcx; je 1f; cmp $25,%rcx; je 1f
    jmp emit_var_store
1:  push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rax,-8(%rbp); mov %rcx,-16(%rbp); mov %rdi,-24(%rbp)
    mov %rcx,%rax; call type_size
    add -8(%rbp),%rax; dec %rax; mov %rax,%rdi
    mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call emit_store_typed_word0; leave; ret
emit_load2: # rax slot -> rax=slot+1 payload/ptr, rdx=slot tag/len
    push %rbx; mov %rax,%rbx
    lea s_mov(%rip),%rsi; call emits; mov %rbx,%rax; call emit_slot_stack
    lea s_comma_rdx(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits; lea 1(%rbx),%rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits; pop %rbx; ret
emit_load_var_typed: # rax var entry -> emit value load
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rax,-8(%rbp)
    mov 24(%rax),%rax; mov -8(%rbp),%rcx; mov 40(%rcx),%rdi
    cmp $6,%rax; je 6f
    cmp $7,%rax; je 7f; cmp $9,%rax; je 7f; cmp $10,%rax; je 7f
    cmp $8,%rax; je 7f; cmp $21,%rax; je 7f; cmp $22,%rax; je 7f
    cmp $23,%rax; je 7f; cmp $24,%rax; je 7f; cmp $25,%rax; je 7f
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load; leave; ret
6:  call type_size; mov -8(%rbp),%rcx; add 16(%rcx),%rax; dec %rax
    call emit_lea_slot; leave; ret
7:  call type_size; cmp $2,%rax; jne 71f
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_load2; leave; ret
71: mov %rax,-16(%rbp)
    lea s_mov(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_slot_stack
    lea s_comma_rdx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; add -16(%rbp),%rax; dec %rax
    call emit_lea_slot; leave; ret
emit_field_from_ptr: # rdi off rsi kind rdx aux; runtime %rax=base ptr
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rsi,%rax; mov %rdx,%rdi; call type_size; mov %rax,-32(%rbp)
    cmpq $6,-16(%rbp); je 6f
    cmpq $7,-16(%rbp); je 7f; cmpq $9,-16(%rbp); je 7f; cmpq $10,-16(%rbp); je 7f
    cmpq $8,-16(%rbp); je 8f; cmpq $21,-16(%rbp); je 8f; cmpq $22,-16(%rbp); je 8f
    cmpq $23,-16(%rbp); je 8f; cmpq $24,-16(%rbp); je 8f; cmpq $25,-16(%rbp); je 8f
    lea s_mov_off_rax(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_raxmem_rax_end(%rip),%rsi; call emits; leave; ret
8:  # CL13 fat field: word0 -> %rax, word1 -> %rdx
    lea s_mov_off_rax(%rip),%rsi; call emits
    mov -8(%rbp),%rax; inc %rax; imul $8,%rax; call emitnum
    lea s_rax_rdx_end(%rip),%rsi; call emits
    lea s_mov_off_rax(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_raxmem_rax_end(%rip),%rsi; call emits; leave; ret
6:  lea s_lea(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_raxmem_rax_end(%rip),%rsi; call emits; leave; ret
7:  lea s_mov_off_rax(%rip),%rsi; call emits
    mov -8(%rbp),%rax; add -32(%rbp),%rax; dec %rax; imul $8,%rax; call emitnum
    lea s_rax_rdx_end(%rip),%rsi; call emits
    lea s_lea(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_raxmem_rax_end(%rip),%rsi; call emits; leave; ret
emit_field_from_slot: # rdi base rsi structsize rdx off rcx kind r8 aux
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    mov %rcx,%rax; mov %r8,%rdi; call type_size; mov %rax,-48(%rbp)
    mov -8(%rbp),%rax; add -16(%rbp),%rax; dec %rax; sub -24(%rbp),%rax
    mov %rax,-56(%rbp) # word0 slot
    cmpq $6,-32(%rbp); je 6f
    cmpq $7,-32(%rbp); je 7f; cmpq $9,-32(%rbp); je 7f; cmpq $10,-32(%rbp); je 7f
    cmpq $8,-32(%rbp); je 8f; cmpq $21,-32(%rbp); je 8f; cmpq $22,-32(%rbp); je 8f
    cmpq $23,-32(%rbp); je 8f; cmpq $24,-32(%rbp); je 8f; cmpq $25,-32(%rbp); je 8f
    lea s_mov(%rip),%rsi; call emits; mov -56(%rbp),%rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits; leave; ret
8:  lea s_mov(%rip),%rsi; call emits; mov -56(%rbp),%rax; dec %rax; call emit_slot_stack
    lea s_comma_rdx(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits; mov -56(%rbp),%rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits; leave; ret
6:  mov -56(%rbp),%rax; call emit_lea_slot; leave; ret
7:  lea s_mov(%rip),%rsi; call emits
    mov -56(%rbp),%rax; sub -48(%rbp),%rax; inc %rax; call emit_slot_stack
    lea s_comma_rdx(%rip),%rsi; call emits
    mov -56(%rbp),%rax; call emit_lea_slot; leave; ret
emit_store_typed_ptr: # rdi off rsi kind rdx aux; runtime %rcx=base %rax/%rdx val
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rsi,%rax; mov %rdx,%rdi; call type_size; mov %rax,-32(%rbp)
    cmpq $6,-16(%rbp); je 6f
    cmpq $7,-16(%rbp); je 7f; cmpq $9,-16(%rbp); je 7f
    cmpq $10,-16(%rbp); je 7f; cmpq $8,-16(%rbp); je 7f
    cmpq $21,-16(%rbp); je 7f; cmpq $22,-16(%rbp); je 7f
    cmpq $23,-16(%rbp); je 7f; cmpq $24,-16(%rbp); je 7f; cmpq $25,-16(%rbp); je 7f
    lea s_mov_rax_off_rcx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum; lea s_rcx_end(%rip),%rsi; call emits
    pop %rbx; leave; ret
6:  xor %rbx,%rbx
61: cmp -32(%rbp),%rbx; jae 69f
    lea s_mov_off_rax(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum; lea s_rax_r8_end(%rip),%rsi; call emits
    lea s_mov_r8(%rip),%rsi; call emits
    mov -8(%rbp),%rax; add %rbx,%rax; imul $8,%rax; call emitnum
    lea s_rcx_end(%rip),%rsi; call emits; inc %rbx; jmp 61b
69: pop %rbx; leave; ret
7:  lea s_mov_rdx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; add -32(%rbp),%rax; dec %rax; imul $8,%rax; call emitnum
    lea s_rcx_end(%rip),%rsi; call emits
    cmpq $2,-32(%rbp); jne 71f
    lea s_mov_rax_off_rcx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum; lea s_rcx_end(%rip),%rsi; call emits
    pop %rbx; leave; ret
71: decq -32(%rbp); jmp 6b
materialize_pair: # rdi kind rsi aux: if register-pair composite, spill to temp
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $7,%rdi; je 1f; cmp $8,%rdi; je 1f
    cmp $9,%rdi; je 1f; cmp $10,%rdi; je 1f; leave; ret
1:  mov %rdi,%rax; mov %rsi,%rdi; call type_size; cmp $2,%rax; jne 9f
    mov $2,%rdi; call alloc_temp; mov %rax,-24(%rbp)
    lea 1(%rax),%rdi; mov -8(%rbp),%rsi; mov -16(%rbp),%rdx
    call emit_store_typed_word0
    mov -24(%rbp),%rax; inc %rax; call emit_lea_slot
9:  leave; ret
ctor_pad_payload: # rdi full payload words W, rsi present P (CL3)
    # Tagged size>2 convention: %rax is ALWAYS a payload pointer.
    # A ctor whose payload is narrower than the full tagged type
    # (Err(7) in Result<String,i64>, small enum variant) arrives as
    # a value (P<=1) or short pointer (P>1); spill it into a
    # zero-padded temp of W words and lea word0 into %rax.
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmpq $1,-8(%rbp); jbe 9f
    mov -16(%rbp),%rax; cmp -8(%rbp),%rax; jae 9f
    mov -8(%rbp),%rdi; call alloc_temp
    add -8(%rbp),%rax; dec %rax; mov %rax,-24(%rbp) # word0 slot
    cmpq $1,-16(%rbp); ja 2f
    lea s_movstore2(%rip),%rsi; call emits
    mov -24(%rbp),%rax; call emit_slot_stack
    lea s_nl(%rip),%rsi; call emits; jmp 3f
2:  mov -24(%rbp),%rdi; mov -16(%rbp),%rsi; call emit_copy_words_slots
3:  mov -16(%rbp),%rbx
31: cmp -8(%rbp),%rbx; jae 4f
    lea s_movq0(%rip),%rsi; call emits
    mov -24(%rbp),%rax; sub %rbx,%rax; call emit_slot_stack
    lea s_nl(%rip),%rsi; call emits
    inc %rbx; jmp 31b
4:  mov -24(%rbp),%rax; call emit_lea_slot
9:  pop %rbx; leave; ret
materialize_tagged_full: # rdi kind rsi aux (CL3 nested ctor payload)
    # A tagged payload of size>2 arrives as %rax=payload ptr,
    # %rdx=tag; as a ctor payload it must become a full memory
    # image (payload words + tag word) behind one pointer.
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $7,%rdi; je 1f; cmp $9,%rdi; je 1f; cmp $10,%rdi; je 1f
    leave; ret
1:  mov %rdi,%rax; mov %rsi,%rdi; call type_size
    cmp $2,%rax; jbe 9f
    mov %rax,-24(%rbp); mov %rax,%rdi; call alloc_temp
    add -24(%rbp),%rax; dec %rax; mov %rax,-32(%rbp) # word0 slot
    mov %rax,%rdi; mov -24(%rbp),%rsi; dec %rsi
    call emit_copy_words_slots
    lea s_mov_rdx(%rip),%rsi; call emits
    mov -32(%rbp),%rax; sub -24(%rbp),%rax; inc %rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    mov -32(%rbp),%rax; call emit_lea_slot
9:  leave; ret
struct_field_slot: # rax base, rdi struct id, rsi idx -> rax field word0 slot
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rax,-8(%rbp); mov %rdi,-16(%rbp); mov %rsi,-24(%rbp)
    mov %rdi,%rax; call struct_entry; mov %rax,-32(%rbp)
    mov %rax,%rdi; mov -24(%rbp),%rsi; call member_info
    mov $6,%rax; mov -16(%rbp),%rdi; call type_size
    add -8(%rbp),%rax; dec %rax; sub member_off(%rip),%rax
    leave; ret
register_fn: # rax ptr rdx len, param_count/param_types/fn_ret_type globals
    push %rbx; push %r12; push %r13
    mov %rax,%r12; mov %rdx,%r13
    call find_fn; cmp $0,%rax; jl 20f
    # existing: only a decl may be followed by a definition
    imul $384,%rax; lea fns(%rip),%rsi; add %rax,%rsi
    cmpq $0,184(%rsi); jne die
    cmpq $0,fn_is_decl(%rip); jne die
    lea fns(%rip),%rcx; mov %rsi,%rax; sub %rcx,%rax; xor %rdx,%rdx
    mov $384,%rcx; div %rcx; lea ffi_kind_arr(%rip),%rcx
    cmpq $0,(%rcx,%rax,8); jne die_ffi
    # decl/def sret guard: if either side is sret (struct/enum payload),
    # ret kind/aux, sret size and param count must match exactly, else
    # the callee writes through a garbage %r10 / caller temp stays stale.
    cmpq $0,320(%rsi); jne 205f; cmpq $0,fn_sret_size(%rip); je 206f
205: mov 16(%rsi),%rax; cmp fn_ret_type(%rip),%rax; jne die_type
    mov 80(%rsi),%rax; cmp fn_ret_aux(%rip),%rax; jne die_type
    mov 320(%rsi),%rax; cmp fn_sret_size(%rip),%rax; jne die_type
    mov 24(%rsi),%rax; cmp param_count(%rip),%rax; jne die_type
206: movq $1,184(%rsi); mov $-1,%rbx; jmp 21f
20: mov fncount(%rip),%rbx; cmp $16384,%rbx; jae die_limit
    lea fns(%rip),%rsi; mov %rbx,%rax; imul $384,%rax; add %rax,%rsi
    movq $1,184(%rsi); cmpq $0,fn_is_decl(%rip); je 21f; movq $0,184(%rsi)
21:
    mov %r12,(%rsi); mov %r13,8(%rsi)
    mov fn_ret_type(%rip),%rax; mov %rax,16(%rsi)
    mov param_count(%rip),%rax; mov %rax,24(%rsi)
    mov fn_ret_aux(%rip),%rax; mov %rax,80(%rsi)
    xor %rcx,%rcx
1:  cmp $6,%rcx; jae 26f; lea param_types(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,32(%rsi,%rcx,8)
    lea param_auxs(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,88(%rsi,%rcx,8)
    inc %rcx; jmp 1b
26: # CL14: copy params 6..11 into fn_param_x side table
    push %rsi
    mov %rsi,%rax; lea fns(%rip),%rcx; sub %rcx,%rax
    xor %rdx,%rdx; mov $384,%rcx; div %rcx
    imul $6,%rax; imul $40,%rax; lea fn_param_x(%rip),%rcx; add %rcx,%rax
    mov %rax,%r8; mov $6,%rcx
261: cmp $12,%rcx; jae 262f
    lea param_types(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,(%r8)
    lea param_auxs(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,8(%r8)
    lea param_name_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,16(%r8)
    lea param_name_lens(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,24(%r8)
    lea param_lt_ids(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,32(%r8)
    add $40,%r8; inc %rcx; jmp 261b
262: pop %rsi
    mov inline_body_ptr(%rip),%rax; mov %rax,192(%rsi)
    mov inline_body_len(%rip),%rax; mov %rax,200(%rsi)
    mov inline_elig(%rip),%rax; mov %rax,208(%rsi)
    cmpq $3,param_count(%rip); ja 21f
    cmpq $0,fn_inline_mark(%rip); jne reg_mark
    cmpq $2,fn_ret_type(%rip); ja 21f
    xor %rcx,%rcx
22: cmp param_count(%rip),%rcx; jae 23f
    lea param_types(%rip),%rax; cmpq $2,(%rax,%rcx,8); ja 21f
    inc %rcx; jmp 22b
reg_mark: # inline-marked: ret i64/bool/Option/Result, params scalar/ref/&str/&Struct
    cmpq $2,fn_ret_type(%rip); jbe reg_mark_params
    cmpq $9,fn_ret_type(%rip); je reg_mark_params
    cmpq $10,fn_ret_type(%rip); je reg_mark_params
    cmpq $13,fn_ret_type(%rip); jne 21f
reg_mark_params:
    xor %rcx,%rcx
reg_mark_loop: cmp param_count(%rip),%rcx; jae 23f
    lea param_types(%rip),%rax; mov (%rax,%rcx,8),%rax
    cmp $2,%rax; jbe reg_mark_next
    cmp $4,%rax; je reg_mark_next
    cmp $5,%rax; je reg_mark_next
    cmp $8,%rax; je reg_mark_next
    cmp $11,%rax; je reg_mark_next
    cmp $12,%rax; je reg_mark_next
    cmp $26,%rax; je reg_mark_next
    cmp $27,%rax; je reg_mark_next
    cmp $13,%rax; je reg_mark_next
    cmp $16,%rax; je reg_mark_next
    cmp $17,%rax; je reg_mark_next
    jmp 21f
reg_mark_next: inc %rcx; jmp reg_mark_loop
23: mov %r12,%rax; mov %r13,%rdx; push %rsi; call kwid; pop %rsi
    cmp $10,%rax; jne 24f
21: movq $0,208(%rsi)
24: cmpq $0,208(%rsi); je 241f
    cmpq $0,fn_inline_mark(%rip); je 241f
    movq $2,208(%rsi) # elig 2 = inline-marked (hot)
241: movq $0,264(%rsi)
    mov fn_unsafe(%rip),%rax; mov %rax,272(%rsi)
    mov 192(%rsi),%r8; test %r8,%r8; jz 26f
    mov %r8,%r11; mov 200(%rsi),%r9; add %r8,%r9
41: lea (%r8,%r13),%rax; cmp %r9,%rax; ja 26f
    cmp %r11,%r8; je 42f
    movzbq -1(%r8),%rcx; push %r8; mov %rcx,%r8; call isident; pop %r8; jc 49f
42: xor %rcx,%rcx
43: cmp %r13,%rcx; jae 44f
    mov (%r12,%rcx),%al; cmp %al,(%r8,%rcx); jne 49f
    inc %rcx; jmp 43b
44: lea (%r8,%r13),%rax
45: cmp %r9,%rax; jae 26f; movzbq (%rax),%rcx
    cmp $32,%rcx; je 451f; cmp $9,%rcx; je 451f
    cmp $10,%rcx; je 451f; cmp $13,%rcx; jne 46f
451: inc %rax; jmp 45b
46: cmp $40,%rcx; jne 49f
    movq $1,264(%rsi); jmp 26f
49: inc %r8; jmp 41b
26: xor %rcx,%rcx
25: cmp $6,%rcx; jae 2f
    lea param_name_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    cmp $3,%rcx; jae 251f; mov %rax,216(%rsi,%rcx,8); jmp 252f
251: lea -3(%rcx),%rdx; mov %rax,136(%rsi,%rdx,8)
252: lea param_name_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    cmp $3,%rcx; jae 253f; mov %rax,240(%rsi,%rcx,8); jmp 254f
253: lea -3(%rcx),%rdx; mov %rax,160(%rsi,%rdx,8)
254: inc %rcx; jmp 25b
2:  mov gen_nparams(%rip),%rax; mov %rax,280(%rsi)
    lea gen_name_ptrs(%rip),%rax; mov (%rax),%rax; mov %rax,288(%rsi)
    lea gen_name_lens(%rip),%rax; mov (%rax),%rax; mov %rax,296(%rsi)
    lea gen_name_ptrs(%rip),%rax; mov 8(%rax),%rax; mov %rax,304(%rsi)
    lea gen_name_lens(%rip),%rax; mov 8(%rax),%rax; mov %rax,312(%rsi)
    mov fn_sret_size(%rip),%rax; mov %rax,320(%rsi)
    mov ret_ref_param(%rip),%rax; mov %rax,328(%rsi)
    xor %rcx,%rcx
28: cmp $6,%rcx; jae 29f
    lea param_lt_ids(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,336(%rsi,%rcx,8); inc %rcx; jmp 28b
29:
    cmpq $0,gen_nparams(%rip); je 27f
    cmpq $0,208(%rsi); jne 27f; movq $1,208(%rsi)
27: cmp $0,%rbx; jl 3f; incq fncount(%rip)
    lea fn_srcbase(%rip),%rax; mov srcbase(%rip),%rdx; mov %rdx,(%rax,%rbx,8)
    lea fn_endp(%rip),%rax; mov endp(%rip),%rdx; mov %rdx,(%rax,%rbx,8)
    lea fn_origin(%rip),%rax; mov arena_origin(%rip),%rdx; mov %rdx,(%rax,%rbx,8)
3:  pop %r13; pop %r12; pop %rbx; ret
find_fn: # rax ptr rdx len -> rax idx or -1 (main aliases normalized by kwid)
    push %rbx; push %r12; push %r13; push %r14
    mov %rax,%r12; mov %rdx,%r13; xor %rbx,%rbx
    call kwid; mov %rax,%r14
1:  cmp fncount(%rip),%rbx; jae 9f
    lea fns(%rip),%rsi; mov %rbx,%rax; imul $384,%rax; add %rax,%rsi
    cmp $10,%r14; jne 3f
    push %rsi; mov (%rsi),%rax; mov 8(%rsi),%rdx; call kwid; pop %rsi
    cmp $10,%rax; je 7f; jmp 8f
3:  cmp 8(%rsi),%r13; jne 8f; mov (%rsi),%rdi; xor %rcx,%rcx
2:  cmp %r13,%rcx; jae 7f; mov (%r12,%rcx),%al; cmp %al,(%rdi,%rcx); jne 8f; inc %rcx; jmp 2b
7:  mov %rbx,%rax; jmp 10f
8:  inc %rbx; jmp 1b
9:  mov $-1,%rax
10: pop %r14; pop %r13; pop %r12; pop %rbx; ret
