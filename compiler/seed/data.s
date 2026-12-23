# Pirbaba seed compiler module: data (included by compiler/seed/main.s, in order).
.section .data
drop_trait_names: .quad s_drop_t0,s_drop_t1,s_drop_t2
drop_trait_lens: .quad 4,7,21
drop_method_names: .quad s_drop_m0,s_drop_m1,s_drop_m2
drop_method_lens: .quad 4,8,22
.section .rodata
s_sync0: .asciz "Atomic"; s_sync1: .asciz "paromanu"; s_sync2: .asciz "পরমাণু"
s_sync3: .asciz "Mutex"; s_sync4: .asciz "tala"; s_sync5: .asciz "তালা"
s_sync6: .asciz "Channel"; s_sync7: .asciz "channel"; s_sync8: .asciz "চ্যানেল"
s_raw_spawn: .asciz "thread_spawn_raw"
s_raw_spawn_fn: .asciz "thread_spawn_fn_raw"
s_raw_spawn_fn_sized: .asciz "thread_spawn_fn_sized_raw"
s_tk6_pop3: .asciz " pop %rdx\n pop %rsi\n pop %rdi\n"
s_tk6_pop4: .asciz " pop %rcx\n pop %rdx\n pop %rsi\n pop %rdi\n"
s_raw_spawn_sized: .asciz "thread_spawn_sized_raw"
s_bi_tls: .asciz " .byte 100,72,139,4,37,0,0,0,0\n"
s_bi_hostsyms: .asciz " lea __pir_pthread_syms(%rip),%rax\n"
s_pop_rdx_rsi: .asciz "(%rip),%rdi\n pop %rdx\n pop %rsi\n"
s_pop_rsi: .asciz " pop %rsi\n"
.section .data
sync_tab: .quad s_sync0,s_sync1,s_sync2,s_sync3,s_sync4,s_sync5,s_sync6,s_sync7,s_sync8
.section .rodata
s_rip_rdi: .asciz "(%rip),%rdi\n"
s_bi_syscall6: .asciz " pop %r9\n pop %r8\n pop %r10\n pop %rdx\n pop %rsi\n pop %rdi\n pop %rax\n syscall\n"
s_bi_atomic_load: .asciz " pop %rcx\n pop %rax\n mov (%rax,%rcx,8),%rax\n"
s_bi_atomic_store: .asciz " pop %rdx\n pop %rcx\n pop %rax\n xchg %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_atomic_add: .asciz " pop %rdx\n pop %rcx\n pop %rax\n lock xadd %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_atomic_cas: .asciz " pop %r8\n pop %rax\n pop %rcx\n pop %rsi\n lock cmpxchg %r8,(%rsi,%rcx,8)\n"
s_bi_call_ptr: .asciz " pop %rdi\n pop %rcx\n call *%rcx\n"
s_bi_call_ptr0_pops: .asciz " pop %rcx\n"
s_bi_call_ptr_pops: .asciz " pop %rdi\n pop %rcx\n"
s_temp_recv_name: .asciz "__pir_temp_recv"
s_bi_call_ptr2_pops: .asciz " pop %rsi\n pop %rdi\n pop %rcx\n"
s_bi_call_ptr3_pops: .asciz " pop %rdx\n pop %rsi\n pop %rdi\n pop %rcx\n"
s_call_rcx: .asciz " push %rbp\n mov %rsp,%rbp\n and $-16,%rsp\n call *%rcx\n mov %rbp,%rsp\n pop %rbp\n"
s_bi_wide_r11: .asciz " pop %r11\n"
s_bi_wide_r10: .asciz " pop %r10\n"
s_bi_wide_r9: .asciz " pop %r9\n"
s_bi_wide_r8: .asciz " pop %r8\n"
s_bi_wide_base: .asciz " pop %rcx\n pop %rdx\n pop %rsi\n pop %rdi\n pop %rax\n"
s_bi_wide_pre: .asciz " push %rbp\n mov %rsp,%rbp\n and $-16,%rsp\n"
s_bi_wide_stack: .asciz " sub $16,%rsp\n mov %r10,(%rsp)\n"
s_bi_wide_stack8: .asciz " mov %r11,8(%rsp)\n"
s_bi_wide_call: .asciz " call *%rax\n mov %rbp,%rsp\n pop %rbp\n"
s_bi_runtime_cell: .asciz " lea __runtime_cells(%rip),%rcx\n lea (%rcx,%rax,8),%rax\n"
s_bi_clone: .asciz " pop %r9\n pop %rsi\n pop %r8\n mov $2952960,%rdi\n lea 56(%r8),%r10\n xor %rdx,%rdx\n mov $56,%rax\n syscall\n test %rax,%rax\n jne 1f\n mov %r8,%rdi\n call *%r9\n mov $60,%rax\n xor %rdi,%rdi\n syscall\n1:\n"
s_bi_pause: .asciz " pause\n"
s_bi_fence: .asciz " mfence\n"
s_tr_i64: .asciz "i64"
s_tr_f64: .asciz "f64"
s_tr_bool: .asciz "bool"
s_tr_us: .asciz "__"
s_tr_fn: .asciz "fn "
s_amp: .asciz "&"
s_amp_mut: .asciz "&mut "
s_comma_ch: .asciz ","
s_rparen_ch: .asciz ")"
m_mod_en: .asciz "module not found"
m_mod_bn: .asciz "মডিউল পাওয়া যায়নি"
m_mod_bl: .asciz "module paoa jayni"
# CL52 cap diagnostics: sized kinds compose file+size+limit into
# cl52_msg_* (modules.s msg_puts/putn/putnum); fixed kinds below.
m_big_en1: .asciz "module too large: "
m_big_en2: .asciz " is "
m_big_en3: .asciz " bytes (limit "
m_big_en4: .asciz " bytes)"
m_big_bn1: .asciz "মডিউল খুব বড়: "
m_big_bn3: .asciz " বাইট ("
m_big_bn4: .asciz " বাইটের বেশি)"
m_big_bl1: .asciz "module khub boro: "
m_big_bl3: .asciz " byte ("
m_big_bl4: .asciz " byte-er beshi)"
m_exp_en1: .asciz "expanded source too large: "
m_exp_en2: .asciz " brings it to "
m_exp_bn2: .asciz " মিলিয়ে "
m_exp_bl2: .asciz " miliye "
m_space: .asciz " "
m_deep_en: .asciz "module nested too deep (limit 16)"
m_deep_bn: .asciz "মডিউল বেশি গভীরে বাসা বেঁধেছে (16-এর বেশি)"
m_deep_bl: .asciz "module beshi gobhire basha bedheche (16-er beshi)"
m_many_en: .asciz "too many module files (limit 256)"
m_many_bn: .asciz "মডিউল খুব বেশি (256-এর বেশি)"
m_many_bl: .asciz "module khub beshi (256-er beshi)"
m_seg_en: .asciz "too many module segments (limit 8192)"
m_seg_bn: .asciz "মডিউল খুব বেশি (8192-এর বেশি)"
m_seg_bl: .asciz "module khub beshi (8192-er beshi)"
m_path_en: .asciz "module path too long (limit 4000 bytes)"
m_path_bn: .asciz "মডিউলের পথ খুব বড় (4000 বাইটের বেশি)"
m_path_bl: .asciz "module-er poth khub boro (4000 byte-er beshi)"
s_slash: .asciz "/"
s_std_slash: .asciz "std/"
s_dotdot_std: .asciz "../std/"
s_dot_prr: .asciz ".prr"
s_vendor_slash: .asciz "vendor/"
s_dotdot_vendor: .asciz "../../vendor/"
s_src_lib: .asciz "/src/lib.prr"
s_lib: .asciz "/lib.prr"
s_mov_rcx_rax8: .asciz " mov (%rax,%rcx,8),%rax\n"
s_cmpimm_rcx: .asciz " cmpq $"
s_comma_rcx_nl: .asciz ",%rcx\n"
s_jae: .asciz " jae "
s_jb: .asciz " jb "
s_add_rax_pre: .asciz " add %rax,"; s_sub_rax_pre: .asciz " sub %rax,"
s_shl: .asciz " shl $"
s_divpow_pre: .asciz " mov %rax,%rcx\n sar $63,%rcx\n and $"
s_divpow_mid: .asciz ",%rcx\n add %rcx,%rax\n sar $"
s_modpow_pre: .asciz " mov %rax,%rcx\n and $"
s_modpow_mid: .asciz ",%rax\n test %rcx,%rcx\n jns "
s_test_rax_je: .asciz " test %rax,%rax\n je "
s_neg_rcx: .asciz " neg %rcx\n"
s_pop_rcx: .asciz " pop %rcx\n"
s_rbp_rcx8: .asciz "(%rbp,%rcx,8)\n"
s_rbp_rax8: .asciz "(%rbp,%rax,8),%rax\n"
s_Ltrap: .asciz ".Ltrap"; s_Lok: .asciz ".Lok"
s_jae_trap: .asciz " jae .Ltrap101\n"
s_lparen_rbp: .asciz "(%rbp,"; s_rparen8_rax: .asciz ",8),%rax\n"
s_rparen8_nl: .asciz ",8)\n"; s_mov_rax_rcx2: .asciz " mov %rax,%rcx\n"
s_rbp_rax8_store: .asciz "(%rbp,%rax,8)\n"; s_rparen_rcx: .asciz "),%rcx\n"
s_trap_exit: .asciz " mov $101,%rdi\n mov $60,%rax\n syscall\n"
s_mov_rax_rcxmem: .asciz " mov %rax,(%rcx)\n"
s_mov_rdx: .asciz " mov %rdx,"
s_comma_rdx: .asciz ",%rdx\n"
s_mov_off_rax_rcx: .asciz " mov "
s_rax_rcx_end: .asciz "(%rax),%rcx\n"
s_mov_rcx: .asciz " mov %rcx,"
s_mov_rax_off_rcx: .asciz " mov %rax,"
s_rcx_end: .asciz "(%rcx)\n"
s_mov_off_rax: .asciz " mov "
s_raxmem_rax_end: .asciz "(%rax),%rax\n"
s_test_rdx: .asciz " test %rdx,%rdx\n"
s_mov_rdx_rax: .asciz " mov %rdx,%rax\n"
s_zero_rdx1: .asciz " xor %eax,%eax\n mov $1,%rdx\n"
s_movimm_rdx: .asciz " mov $"
s_rdx_nl: .asciz ",%rdx\n"
s_section_ro: .asciz "\n.section .rodata\n"
s_Lstr: .asciz ".Lstr"
s_byte: .asciz ": .byte "
s_zero_byte: .asciz "0"
s_comma_zero: .asciz ",0"
s_bi_syscall: .asciz " pop %rdx\n pop %rsi\n pop %rdi\n pop %rax\n syscall\n"
s_bi_load8: .asciz " pop %rcx\n pop %rax\n movzbq (%rax,%rcx),%rax\n"
s_bi_store8: .asciz " pop %rdx\n pop %rcx\n pop %rax\n mov %dl,(%rax,%rcx)\n mov %rdx,%rax\n"
s_bi_load64: .asciz " pop %rcx\n pop %rax\n mov (%rax,%rcx,8),%rax\n"
s_bi_load64_byte: .asciz " pop %rcx\n pop %rax\n mov (%rax,%rcx),%rax\n"
s_bi_store64_byte: .asciz " pop %rdx\n pop %rcx\n pop %rax\n mov %rdx,(%rax,%rcx)\n mov %rdx,%rax\n"
s_bi_store64: .asciz " pop %rdx\n pop %rcx\n pop %rax\n mov %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_memcpy: .asciz " pop %rcx\n pop %rsi\n pop %rdi\n mov %rcx,%rax\n rep movsb\n"
s_bi_memcpy_pops: .asciz " pop %rcx\n pop %rsi\n pop %rdi\n"
s_movb_pre: .asciz " movzbq "; s_movb_mid: .asciz "(%rsi),%rdx\n mov %dl,"; s_movb_post: .asciz "(%rdi)\n"
s_mc1: .asciz " movzbq 0(%rsi),%rdx\n mov %dl,0(%rdi)\n"
s_mc8a: .asciz " mov 0(%rsi),%rdx\n mov "; s_mc8b: .asciz "(%rsi),%rcx\n mov %rdx,0(%rdi)\n mov %rcx,"
s_mc4a: .asciz " movl 0(%rsi),%edx\n movl "; s_mc4b: .asciz "(%rsi),%ecx\n mov %edx,0(%rdi)\n mov %ecx,"
s_mc2a: .asciz " movzwq 0(%rsi),%rdx\n movzwq "; s_mc2b: .asciz "(%rsi),%rcx\n mov %dx,0(%rdi)\n mov %cx,"
s_mc_post: .asciz "(%rdi)\n"
s_mg_pre: .asciz " push %rax\n test %rax,%rax\n jns "
s_mg_mid1: .asciz "\n neg %rax\n"; s_mg_push: .asciz ": push %rax\n movabs $"
s_mg_mul: .asciz ",%rcx\n mul %rcx\n"
s_mg_poprax: .asciz " pop %rax\n"; s_mg_peek: .asciz " mov (%rsp),%rax\n"
s_mg_mid: .asciz " sub %rdx,%rax\n shr $1,%rax\n add %rdx,%rax\n shr $"
s_mg_comma: .asciz ",%rax\n"; s_mg_imul: .asciz " imul $"
s_mg_modtail: .asciz ",%rax\n pop %rcx\n sub %rax,%rcx\n mov %rcx,%rax\n"
s_mg_tail: .asciz " pop %rcx\n test %rcx,%rcx\n jns "
s_mg_tail2: .asciz "\n neg %rax\n"; s_mg_end: .asciz ":\n"
s_Lmg: .asciz ".Lmg"; s_Lmgend: .asciz ".Lmgend"
s_bi_load8d: .asciz " movzbq (%rax,%rcx),%rax\n"
s_bi_store8d: .asciz " mov %dl,(%rax,%rcx)\n mov %rdx,%rax\n"
s_bi_load64d: .asciz " mov (%rax,%rcx,8),%rax\n"
s_bi_store64d: .asciz " mov %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_memcpyd: .asciz " mov %rcx,%rax\n rep movsb\n"
s_bi_xchgd: .asciz " xchg %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_xaddd: .asciz " lock xadd %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_load8p: .asciz " movzbq "; s_bi_store8p: .asciz " mov %dl,"
s_bi_load64p: .asciz " mov "; s_bi_store64p: .asciz " mov %rdx,"
s_bi_xchgp: .asciz " xchg %rdx,"; s_bi_xaddp: .asciz " lock xadd %rdx,"
s_bi_addp: .asciz " lock addq $"; s_bi_addidx: .asciz ",(%rax,%rcx,8)\n"
s_bi_disp8s: .asciz "(%rax)\n"; s_bi_disp8sr: .asciz "(%rax)\n mov %rdx,%rax\n"
s_bi_disp64s: .asciz "(%rax),%rax\n"
s_jmp_trap: .asciz " jmp .Ltrap101\n"
s_movabs_pre: .asciz " movabs $"; s_mov_rcx_pre: .asciz " mov %rcx,"; s_movqimm: .asciz " movq $"
bi_r0: .asciz "%rax"; bi_r1: .asciz "%rcx"; bi_r2: .asciz "%rdx"
bi_m0: .asciz "%rdi"; bi_m1: .asciz "%rsi"
.section .data
bi_regs: .quad bi_r0,bi_r1,bi_r2
bi_mregs: .quad bi_m0,bi_m1,bi_r1
.section .rodata
s_bi_arg: .asciz " mov __argv(%rip),%rcx\n mov (%rcx,%rax,8),%rax\n"
s_bi_argc: .asciz " mov __argc(%rip),%rax\n"
s_section_text: .asciz "\n.text\n"
s_lea_str: .asciz " lea "
s_rip_rax: .asciz "(%rip),%rax\n"
s_rip_rdx: .asciz "(%rip),%rdx\n"
s_lea_vt: .asciz " lea .Lvt_"
s_vt_label: .asciz ".Lvt_"
s_us: .asciz "_"
s_quad_sp: .asciz " .quad "
s_cast_bool: .asciz " cmp $0,%rax\n setne %al\n movzbq %al,%rax\n"
s_cast_to_f64: .asciz " cvtsi2sd %rax,%xmm0\n movq %xmm0,%rax\n"
s_cast_f64_bool: .asciz " movq %rax,%xmm0\n xor %ecx,%ecx\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n setne %al\n setp %dl\n or %dl,%al\n movzbq %al,%rax\n"
s_cast_f64_i64: .asciz " movq %rax,%xmm0\n ucomisd %xmm0,%xmm0\n jp 9f\n movabs $4890909195324358656,%rcx\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n jae 8f\n movabs $-4332462841530417152,%rcx\n movq %rcx,%xmm1\n ucomisd %xmm0,%xmm1\n ja 7f\n cvttsd2si %xmm0,%rax\n jmp 6f\n9: xor %eax,%eax\n jmp 6f\n8: movabs $9223372036854775807,%rax\n jmp 6f\n7: movabs $-9223372036854775808,%rax\n6:\n"
s_mov_slot_r10_pre: .asciz " mov -"
s_rbp_r10_nl: .asciz "(%rbp),%r10\n"
s_mov_vt_r10_pre: .asciz " mov "
s_vt_r10_post: .asciz "(%r10),%r10\n call *%r10\n"
s_comma_r10: .asciz ",%r10\n"; s_comma_r11: .asciz ",%r11\n"
s_vt_r11_post: .asciz "(%r11),%r11\n call *%r11\n"
s_Larm: .asciz ".Larm"; s_Lbody: .asciz ".Lbody"
s_mov_raxmem_rax: .asciz " mov (%rax),%rax\n"
s_comma_minus: .asciz ",-"
s_movq_dollar: .asciz " movq $"
s_cmpq0_minus: .asciz " cmpq $0,-"
s_rbp_je: .asciz "(%rbp)\n je "
s_Ldf: .asciz ".Ldf"
s_pn_lea_dropthunk: .asciz " lea .Ldropthunk"
s_pn_lea_deferthunk: .asciz " lea .Ldeferthunk"
s_pn_rip_rdi: .asciz "(%rip),%rdi\n"
s_pn_rbp_rsi: .asciz "(%rbp),%rsi\n"
s_pn_rbp_rdx: .asciz "(%rbp),%rdx\n"
s_pn_mov_rbp_rsi: .asciz " mov %rbp,%rsi\n xor %edx,%edx\n"
s_pn_call_push: .asciz " call __pir_cleanup_push\n mov %rax,-"
s_pn_call_remove: .asciz "(%rbp),%rdi\n call __pir_cleanup_remove\n"
s_pn_mov_minus: .asciz " mov -"
s_pn_Ldropthunk: .asciz ".Ldropthunk"
s_pn_Ldeferthunk: .asciz ".Ldeferthunk"
s_pn_Ldeferdone: .asciz ".Ldeferdone"
s_pn_Lcatch: .asciz ".Lcatch"
s_pn_Lcatchdone: .asciz ".Lcatchdone"
s_pn_jmp: .asciz " jmp "
s_pn_colon_nl: .asciz ":\n"
s_pn_thunk_pro: .asciz ":\n push %rbp\n mov %rdi,%rbp\n"
s_pn_thunk_epi: .asciz " pop %rbp\n ret\n"
s_pn_ret: .asciz " ret\n"
s_pn_push_rdi: .asciz " push %rdi\n"
s_pn_pop_rcx: .asciz " pop %rcx\n"
s_wrap_push: .asciz " push %rax\n"
s_wrap_add: .asciz " pop %rcx\n add %rcx,%rax\n"
s_wrap_sub: .asciz " pop %rcx\n sub %rax,%rcx\n mov %rcx,%rax\n"
s_wrap_mul: .asciz " pop %rcx\n imul %rcx,%rax\n"
s_wrap_neg: .asciz " neg %rax\n"
s_wrap_shl: .asciz " mov %rax,%rcx\n pop %rax\n shl %cl,%rax\n"
s_wrap_shr: .asciz " mov %rax,%rcx\n pop %rax\n sar %cl,%rax\n"
s_tzcnt: .asciz " tzcnt %rax,%rax\n"
s_popcnt: .asciz " popcnt %rax,%rax\n"
s_memchr_simd: .asciz " pop %r9\n pop %rdx\n pop %rcx\n pop %rsi\n mov %r9,%r8\n cmp $0,%r8\n jge 1f\n xor %r8,%r8\n1: and $255,%rdx\n mov %rdx,%r9\n movd %edx,%xmm0\n punpcklbw %xmm0,%xmm0\n punpcklwd %xmm0,%xmm0\n punpckldq %xmm0,%xmm0\n punpcklqdq %xmm0,%xmm0\n2: mov %r8,%rax\n add $32,%rax\n cmp %rcx,%rax\n ja 3f\n movdqu (%rsi,%r8),%xmm1\n pcmpeqb %xmm0,%xmm1\n pmovmskb %xmm1,%eax\n movdqu 16(%rsi,%r8),%xmm2\n pcmpeqb %xmm0,%xmm2\n pmovmskb %xmm2,%edx\n mov %eax,%r11d\n or %edx,%eax\n jne 4f\n add $32,%r8\n jmp 2b\n4: test %r11d,%r11d\n je 5f\n bsf %r11d,%eax\n add %r8,%rax\n jmp 9f\n5: bsf %edx,%eax\n lea 16(%r8,%rax),%rax\n jmp 9f\n3: mov %r8,%rax\n add $16,%rax\n cmp %rcx,%rax\n ja 6f\n movdqu (%rsi,%r8),%xmm1\n pcmpeqb %xmm0,%xmm1\n pmovmskb %xmm1,%eax\n test %eax,%eax\n je 7f\n bsf %eax,%eax\n add %r8,%rax\n jmp 9f\n7: add $16,%r8\n6: cmp %rcx,%r8\n jae 8f\n movzbq (%rsi,%r8),%rax\n cmp %r9,%rax\n je 1f\n inc %r8\n jmp 6b\n1: mov %r8,%rax\n jmp 9f\n8: mov $-1,%rax\n9:\n"
s_cl25_vec_push: .asciz " push %rbx\n push %r12\n push %r13\n push %rdi\n"
s_cl25_map_push: .asciz " push %rbx\n push %r12\n push %r13\n push %r14\n push %rdi\n sub $8,%rsp\n"
s_cl25_lea_minus_rcx: .asciz " lea -"
s_cl25_rbp_rcx: .asciz "(%rbp),%rcx\n"
s_cl25_mov_sp_rcx: .asciz " mov "
s_cl25_rsp_rcx: .asciz "(%rsp),%rcx\n"
s_cl25_lea_rcx: .asciz " lea "
s_cl25_rcx_rcx: .asciz "(%rcx),%rcx\n"
s_cl25_vec_load: .asciz " mov (%rcx),%rbx\n mov 8(%rcx),%r12\n xor %r13,%r13\n"
s_cl25_map_load: .asciz " mov (%rcx),%rbx\n mov 8(%rcx),%r12\n mov 24(%rcx),%r13\n xor %r14,%r14\n"
s_cl25_L: .asciz ".Ldropelem"
s_cl25_colon: .asciz ":\n"
s_cl25_vec_cmp: .asciz " cmp %r12,%r13\n jae .Ldropelemend"
s_cl25_map_cmp: .asciz " cmp %r13,%r14\n jae .Ldropelemend"
s_cl25_nl: .asciz "\n"
s_cl25_vec_idx: .asciz " mov %r13,%rcx\n imul $"
s_cl25_map_state: .asciz " mov %r14,%rcx\n shl $4,%rcx\n cmpq $1,8(%rbx,%rcx)\n jne .Ldropelemnext"
s_cl25_map_idx: .asciz " mov %r14,%rcx\n imul $"
s_cl25_rcx_rdi: .asciz ",%rcx\n lea (%rbx,%rcx),%rdi\n"
s_cl25_rcx_rdi_map: .asciz ",%rcx\n lea (%r12,%rcx),%rdi\n"
s_cl25_push_rdi: .asciz " push %rdi\n"
s_cl25_pop_rcx: .asciz " pop %rcx\n"
s_cl25_vec_next: .asciz " inc %r13\n jmp .Ldropelem"
s_cl25_map_next_label: .asciz ".Ldropelemnext"
s_cl25_map_next: .asciz " inc %r14\n jmp .Ldropelem"
s_cl25_end_label: .asciz ".Ldropelemend"
s_cl25_vec_pop: .asciz " pop %rdi\n pop %r13\n pop %r12\n pop %rbx\n"
s_cl25_map_pop: .asciz " add $8,%rsp\n pop %rdi\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n"
s_pn_panic_call: .asciz " mov %rax,%rdi\n call __pir_panic\n jmp .Ltrap101\n"
s_pn_zero_rax: .asciz " xor %eax,%eax\n"
s_pn_catch_call: .asciz " mov %rax,%rdi\n mov %rdx,%rsi\n lea "
s_pn_rip_rdx_call: .asciz "(%rip),%rdx\n call __pir_catch\n"
s_lea_minus: .asciz " lea -"
s_call_rax: .asciz " call *%rax\n"
s_mov_rax_rsi: .asciz " mov %rax,%rsi\n"
s_mov_rdx_rdi: .asciz " mov %rdx,%rdi\n"
s_mov_rax_rdi: .asciz " mov %rax,%rdi\n"
s_mov_rdx_rsi: .asciz " mov %rdx,%rsi\n"
s_mov_rcx_rdx: .asciz " mov %rcx,%rdx\n"
s_xor_edx: .asciz " xor %edx,%edx\n"
s_immend_rdi: .asciz ",%rdi\n"
s_mov_rdx_off_rcx: .asciz " mov %rdx,"
s_off_rcx_nl: .asciz "(%rcx)\n"
l_pir_alloc: .asciz "__pir_alloc"
l_pir_spawn: .asciz "__pir_spawn_task"
l_pir_join: .asciz "__pir_task_poll"
l_pir_ready: .asciz "__pir_ready_poll"
l_pir_sleep: .asciz "__pir_sleep_poll"
l_pir_yield: .asciz "__pir_yield_poll"
l_pir_tramp: .asciz "__pir_tramp"
l_pir_block_on: .asciz "__pir_block_on"
l_pir_block_task: .asciz "__pir_block_task"
l_pir_cancel: .asciz "__pir_cancel_task"
l_pir_select: .asciz "__pir_select_poll"
l_pir_deep: .asciz "__pir_deep_cancel"
s_a_mov_dollar: .asciz " mov $"
s_a_sel_alloc2: .asciz ",%rdi\n call __pir_alloc\n"
s_a_pop_rcx_mov: .asciz " pop %rcx\n mov %rcx,"
s_a_off_rax_nl: .asciz "(%rax)\n"
s_a_sel_tail: .asciz ",(%rax)\n movq $0,8(%rax)\n movq $0,16(%rax)\n mov %rax,%rdx\n"
s_a_fatdrop1: .asciz ",%rdi\n mov "
s_a_fatdrop2: .asciz ",%rsi\n xor %edx,%edx\n"
s_a_thunk_fat: .asciz " mov (%rsp),%rax\n mov (%rax),%rdi\n mov 8(%rax),%rsi\n xor %edx,%edx\n call __pir_deep_cancel\n"
s_a_state_rcx: .asciz " mov -104(%rbp),%rcx\n"
s_a_child: .asciz " mov %rax,8(%rcx)\n mov %rdx,16(%rcx)\n movq $"
s_a_child2: .asciz ",(%rcx)\n"
s_a_save1: .asciz " mov %r10,8352(%rcx)\n mov %r11,8360(%rcx)\n mov %r15,8368(%rcx)\n"
s_a_rest1: .asciz " mov 8352(%rcx),%r10\n mov 8360(%rcx),%r11\n mov 8368(%rcx),%r15\n"
s_a_movsd: .asciz " movsd "
s_a_xmm: .asciz "%xmm"
s_a_comma_off: .asciz ","
s_a_off_rcx: .asciz "(%rcx)\n"
s_a_resume: .asciz ".Laresume_"
s_a_ready: .asciz ".Laready_"
s_a_spill: .asciz ".Laspill_"
s_a_spilled: .asciz ".Laspilled_"
s_a_disp: .asciz ".Ladisp_"
s_a_init: .asciz ".Lainit_"
s_a_restore: .asciz ".Larestore_"
s_a_rested: .asciz ".Larested_"
s_a_poll: .asciz " mov 8(%rcx),%rax\n mov 16(%rcx),%rdi\n mov 24(%rcx),%rsi\n call *%rax\n test %rdx,%rdx\n jne "
s_a_pend1: .asciz " mov -104(%rbp),%rcx\n mov %rbx,8320(%rcx)\n mov %r12,8328(%rcx)\n mov %r13,8336(%rcx)\n mov %r14,8344(%rcx)\n lea -40(%rbp),%rdx\n sub %rsp,%rdx\n cmp $8192,%rdx\n ja .Ltrap101\n mov %rdx,32(%rcx)\n mov %rsp,%rsi\n lea 128(%rcx),%rdi\n mov %rdx,%r8\n shr $3,%r8\n"
s_a_pend2: .asciz ":\n test %r8,%r8\n je "
s_a_pend3: .asciz "\n mov (%rsi),%rax\n mov %rax,(%rdi)\n add $8,%rsi\n add $8,%rdi\n dec %r8\n jmp "
s_a_pend4: .asciz ":\n xor %eax,%eax\n xor %edx,%edx\n jmp "
s_a_colon_nl: .asciz ":\n"
s_a_jmp: .asciz " jmp "
s_a_disp_body: .asciz ":\n mov (%rdi),%rax\n test %rax,%rax\n je "
s_a_disp2: .asciz "\n mov %rdi,%r8\n mov 32(%r8),%rdx\n lea -40(%rbp),%rcx\n sub %rdx,%rcx\n mov %rcx,%rsp\n lea 128(%r8),%rsi\n mov %rcx,%rdi\n shr $3,%rdx\n"
s_a_disp3: .asciz ":\n test %rdx,%rdx\n je "
s_a_disp4: .asciz "\n mov (%rsi),%rax\n mov %rax,(%rdi)\n add $8,%rsi\n add $8,%rdi\n dec %rdx\n jmp "
s_a_disp5: .asciz ":\n mov 8320(%r8),%rbx\n mov 8328(%r8),%r12\n mov 8336(%r8),%r13\n mov 8344(%r8),%r14\n mov %r8,%rcx\n"
s_a_disp6: .asciz " mov (%r8),%rax\n"
s_a_cmp: .asciz " cmp $"
s_a_cmp2: .asciz ",%rax\n je "
s_a_trap: .asciz " jmp .Ltrap101\n"
s_a_prolog: .asciz " mov %rdi,-104(%rbp)\n mov %rsi,24(%rdi)\n"
s_a_env0: .asciz " movq $0,(%rcx)\n movq $0,8(%rcx)\n movq $0,16(%rcx)\n movq $0,24(%rcx)\n movq $0,32(%rcx)\n movq $851201,40(%rcx)\n movq $0,48(%rcx)\n"
s_a_ready1: .asciz ":\n mov -104(%rbp),%rcx\n movq $0,8(%rcx)\n movq $0,16(%rcx)\n"
s_a_mov1_rdx: .asciz " mov $1,%rdx\n"
s_a_alloc16: .asciz " push %rax\n mov $16,%rdi\n call __pir_alloc\n pop %rcx\n mov %rcx,(%rax)\n mov %rax,%rdx\n"
s_a_sleep_state: .asciz " push %rax\n mov $48,%rdi\n call __pir_alloc\n pop %rcx\n movq $0,(%rax)\n mov %rcx,8(%rax)\n movq $0,16(%rax)\n movq $0,24(%rax)\n movq $0,32(%rax)\n mov %rax,%rdx\n"
s_a_yield_state: .asciz " mov $16,%rdi\n call __pir_alloc\n movq $0,(%rax)\n mov %rax,%rdx\n"
s_a_cancel_args: .asciz " mov %rdx,%rdi\n xor %esi,%esi\n"
s_a_push_pair: .asciz " push %rax\n push %rdx\n"
s_a_select_state: .asciz " push %rax\n push %rdx\n mov $32,%rdi\n call __pir_alloc\n pop %rcx\n mov %rcx,24(%rax)\n pop %rcx\n mov %rcx,16(%rax)\n pop %rcx\n mov %rcx,8(%rax)\n pop %rcx\n mov %rcx,(%rax)\n mov %rax,%rdx\n"
s_a_off_rdi_comma: .asciz "(%rdi),"
s_a_movsd_sp: .asciz " movsd "
s_underscore: .asciz "_"
s_a_off_rcx_xmm: .asciz "(%rcx),%xmm"

g_unsafe_fn: .asciz "unsafe fn __pir_cl_"
g_env_param: .asciz "(__pir_env: i64"
g_comma_sp: .asciz ", "
g_colon_sp: .asciz ": "
g_arrow: .asciz ") -> "
g_open: .asciz " {\n"
g_let: .asciz "let "
g_ty_mut: .asciz "mut "; g_ty_eq: .asciz " = "; g_ty_bits: .asciz "bits_f64("
g_ty_comma_sp: .asciz ", "; g_ty_semi_nl: .asciz ";\n"
g_ty_rb_semi: .asciz "];\n"; g_ty_rp_semi: .asciz ");\n"
g_ty_rp_comma: .asciz "), "; g_ty_ne0: .asciz " != 0"
g_ty_cast_i64: .asciz "cast::<i64>("; g_ty_f64bits: .asciz "f64_bits("
g_cap2_pre: .asciz "__pirbaba_cap2("
g_cap_ptr_pre: .asciz "__pirbaba_cap_ptr(__pir_env, "
g_cap_ptr_post: .asciz "), 0, "
g_cap_env: .asciz "__pir_env, "
g_cap_load2_pre: .asciz "__pirbaba_cap_load2(__pir_env, "
g_cap_envword_pre: .asciz "__pirbaba_cap_env(__pir_env, "
g_cap_nodrop_pre: .asciz "__pirbaba_cap_nodrop("
g_cap_guard_pre: .asciz "defer __pirbaba_cap_guard("
g_cap_storeenv_pre: .asciz "defer __pirbaba_cap_store_env(__pir_env, "
g_cap_store2_pre: .asciz "defer __pirbaba_cap_store2(__pir_env, "
g_cap_wb_pre: .asciz "defer __pirbaba_cap_wb("
g_cap_envplus: .asciz "__pir_env + "
g_cap_addr_pre: .asciz "__pirbaba_cap_addr("
cap_bn_1: .asciz "__pirbaba_cap2"; cap_bn_2: .asciz "__pirbaba_cap_nodrop"
cap_bn_3: .asciz "__pirbaba_cap_wb"; cap_bn_4: .asciz "__pirbaba_cap_addr"
cap_bn_5: .asciz "__pirbaba_cap_guard"; cap_bn_6: .asciz "__pirbaba_cap_store2"
cap_bn_7: .asciz "__pirbaba_cap_load2"; cap_bn_8: .asciz "__pirbaba_cap_store_env"
cap_bn_9: .asciz "__pirbaba_cap_ptr"; cap_bn_10: .asciz "__pirbaba_cap_env"
cap_bn_tab: .quad cap_bn_1,cap_bn_2,cap_bn_3,cap_bn_4,cap_bn_5,cap_bn_6,cap_bn_7,cap_bn_8,cap_bn_9,cap_bn_10
s_cap_mov_off_rcx_rax: .asciz " mov "
s_cap_off_rcx_rax_nl: .asciz "(%rcx),%rax\n"
s_cap_mov_off_rax_rax: .asciz " mov "
s_cap_off_rax_rax_nl: .asciz "(%rax),%rax\n"
s_cap_mov_off_rcx_rdx: .asciz " mov "
s_cap_off_rcx_rdx_nl: .asciz "(%rcx),%rdx\n"
s_cap_lea_off_rcx_rax: .asciz " lea "
s_cap_mov_rcx_rax: .asciz " mov %rcx,%rax\n"
s_cap_bool_norm: .asciz " test %rax,%rax\n setne %al\n movzbq %al,%rax\n"
s_cap_mov_rax_rdx: .asciz " mov %rax,%rdx\n"
s_cap_mov_off_rcx_rcx: .asciz " mov "
s_cap_off_rcx_rcx_nl: .asciz "(%rcx),%rcx\n"
s_cap_mov_rdx_rcxmem: .asciz " mov %rdx,(%rcx)\n"
s_cap_mov_rdx_off_rcx: .asciz " mov %rdx,"
s_pop_rdi: .asciz " pop %rdi\n"
s_cap_mov_off_rsi_rax: .asciz " mov "
s_cap_off_rsi_rax_nl: .asciz "(%rsi),%rax\n"
s_cap_mov_rax_off_rdi: .asciz " mov %rax,"
s_cap_off_rdi_nl: .asciz "(%rdi)\n"
s_cap_mov_minus: .asciz " mov -"
g_eq_load: .asciz " = load64(__pir_env, "
g_load_end: .asciz ");\n"
g_load_end_bool: .asciz ") != 0;\n"
g_close: .asciz "\n}\n"
g_i64: .asciz "i64"
g_bool: .asciz "bool"
g_f64: .asciz "f64"
g_ty_str: .asciz "&str"; g_ty_amp: .asciz "&"; g_ty_ampmut: .asciz "&mut "
g_ty_ampdyn: .asciz "&dyn "; g_ty_ampmutdyn: .asciz "&mut dyn "
g_ty_ptrconst: .asciz "*const "; g_ty_ptrmut: .asciz "*mut "
g_ty_option: .asciz "Option<"; g_ty_result: .asciz "Result<"
g_ty_gt: .asciz ">"; g_ty_lt: .asciz "<"; g_ty_lb: .asciz "["
g_ty_rb: .asciz "]"; g_ty_semi: .asciz "; "; g_ty_lp: .asciz "("
g_ty_rp: .asciz ")"; g_ty_comma: .asciz ","
g_ty_future: .asciz "Future<"; g_ty_task: .asciz "Task<"
g_ty_fn: .asciz "fn("; g_ty_i64x4: .asciz "i64x4"; g_ty_f64x2: .asciz "f64x2"
g_ty_ampslice: .asciz "&["; g_ty_ampmutslice: .asciz "&mut ["
g_ty_i8: .asciz "i8"; g_ty_i16: .asciz "i16"; g_ty_i32: .asciz "i32"
g_ty_u8: .asciz "u8"; g_ty_u16: .asciz "u16"; g_ty_u32: .asciz "u32"
g_ty_u64: .asciz "u64"; g_ty_usize: .asciz "usize"; g_ty_isize: .asciz "isize"
g_ty_char: .asciz "char"; g_ty_f32: .asciz "f32"
gt_scalar_tab: .quad 1,2,28,38,39,40,41,42,43,44,45,46,47,48,0
gt_scalar_names: .quad g_i64,g_bool,g_f64,g_ty_i8,g_ty_i16,g_ty_i32,g_ty_u8,g_ty_u16,g_ty_u32,g_ty_u64,g_ty_usize,g_ty_isize,g_ty_char,g_ty_f32,g_i64
g_bits_pre: .asciz " = bits_f64(load64(__pir_env, "
g_bits_end: .asciz "));\n"
g_cl_prefix: .asciz "__pir_cl_"
s_header: .asciz ".text\n.globl _start\n_start:\n mov (%rsp),%rax\n mov %rax,__argc(%rip)\n lea 8(%rsp),%rax\n mov %rax,__argv(%rip)\n lea __pir_tls_main(%rip),%rsi\n mov %rsi,(%rsi)\n mov $4098,%rdi\n mov $158,%rax\n syscall\n test %rax,%rax\n jne .Lpirtls1\n movq $1,__pir_tls_on(%rip)\n lea __runtime_cells(%rip),%rax\n movq $1,4352(%rax)\n.Lpirtls1:\n call main\n mov %rax,%rdi\n mov $231,%rax\n syscall\n.section .bss\n.globl __argc\n.globl __argv\n.globl __runtime_cells\n__argc: .quad 0\n__argv: .quad 0\n__pir_cur: .quad 0\n__pir_end: .quad 0\n__pir_lock: .quad 0\n__pir_ready_head: .quad 0\n__pir_ready_tail: .quad 0\n__pir_ready_len: .quad 0\n__pir_timer_head: .quad 0\n__pir_exec_lock: .quad 0\n__pir_cleanup_head: .quad 0\n__pir_cleanup_lock: .quad 0\n__pir_handler_head: .quad 0\n__pir_handler_lock: .quad 0\n__pir_node_freelist: .quad 0\n__pir_node_cur: .quad 0\n__pir_node_end: .quad 0\n__pir_tls_on: .quad 0\n__pir_tls_main: .quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n__runtime_cells: .quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.text\n.Ltrap101:\n mov $1,%rax\n mov $2,%rdi\n lea .Ltrapmsg(%rip),%rsi\n mov $357,%rdx\n syscall\n mov $101,%rdi\n mov $231,%rax\n syscall\n__pir_alloc:\n push %rbx\n push %r12\n mov %rdi,%rbx\n lea __pir_lock(%rip),%rdi\n mov $6,%rsi\n xor %rdx,%rdx\n xor %r10,%r10\n mov $202,%rax\n syscall\n mov __pir_cur(%rip),%r12\n mov __pir_end(%rip),%rax\n sub %r12,%rax\n cmp %rbx,%rax\n jae __pir_alloc_have\n xor %rdi,%rdi\n mov $12,%rax\n syscall\n mov %rax,%r12\n mov %r12,%rdi\n add %rbx,%rdi\n add $1048576,%rdi\n mov $12,%rax\n syscall\n cmp %rdi,%rax\n jb .Ltrap101\n mov %rax,__pir_end(%rip)\n__pir_alloc_have:\n mov %r12,%rax\n add %rbx,%r12\n mov %r12,__pir_cur(%rip)\n push %rax\n lea __pir_lock(%rip),%rdi\n mov $7,%rsi\n xor %rdx,%rdx\n xor %r10,%r10\n mov $202,%rax\n syscall\n pop %rax\n pop %r12\n pop %rbx\n ret\n__pir_lock_acq:\n mov $1,%rax\n lock xchg %rax,__pir_exec_lock(%rip)\n test %rax,%rax\n je .Lcllk1\n pause\n jmp __pir_lock_acq\n.Lcllk1:\n ret\n__pir_lock_rel:\n xor %eax,%eax\n mov %rax,__pir_exec_lock(%rip)\n ret\n__pir_wake:\n test %rdi,%rdi\n je .Lclw9\n push %rbx\n mov %rdi,%rbx\n call __pir_lock_acq\n cmpq $0,24(%rbx)\n jne .Lclw8\n cmpq $0,32(%rbx)\n jne .Lclw8\n movq $1,32(%rbx)\n movq $0,40(%rbx)\n mov __pir_ready_tail(%rip),%rax\n test %rax,%rax\n je .Lclw1\n mov %rbx,40(%rax)\n jmp .Lclw2\n.Lclw1:\n mov %rbx,__pir_ready_head(%rip)\n.Lclw2:\n mov %rbx,__pir_ready_tail(%rip)\n mov __pir_ready_len(%rip),%rax\n add $1,%rax\n mov %rax,__pir_ready_len(%rip)\n.Lclw8:\n call __pir_lock_rel\n pop %rbx\n.Lclw9:\n ret\n__pir_ready_poll:\n mov (%rdi),%rax\n mov $1,%rdx\n ret\n__pir_yield_poll:\n cmpq $0,(%rdi)\n jne .Lcly1\n movq $1,(%rdi)\n mov %rsi,%rdi\n call __pir_wake\n xor %eax,%eax\n xor %edx,%edx\n ret\n.Lcly1:\n xor %eax,%eax\n mov $1,%rdx\n ret\n__pir_now_ms:\n lea __runtime_cells(%rip),%rax\n cmpq $0,4424(%rax)\n je .Lclnow1\n mov 4432(%rax),%rax\n ret\n.Lclnow1:\n push %rbx\n sub $32,%rsp\n mov $1,%rdi\n mov %rsp,%rsi\n mov $228,%rax\n syscall\n mov (%rsp),%rbx\n imul $1000,%rbx\n mov 8(%rsp),%rax\n cqo\n mov $1000000,%rcx\n idiv %rcx\n add %rbx,%rax\n add $32,%rsp\n pop %rbx\n ret\n__pir_sleep_poll:\n push %rbx\n push %r12\n mov %rdi,%rbx\n mov %rsi,%r12\n cmpq $0,(%rbx)\n jne .Lclsl1\n call __pir_now_ms\n add 8(%rbx),%rax\n mov %rax,(%rbx)\n.Lclsl1:\n call __pir_now_ms\n cmp (%rbx),%rax\n jge .Lclsl9\n mov %r12,16(%rbx)\n cmpq $0,32(%rbx)\n jne .Lclsl8\n call __pir_lock_acq\n cmpq $0,32(%rbx)\n jne .Lclsl7\n mov __pir_timer_head(%rip),%rax\n mov %rax,24(%rbx)\n mov %rbx,__pir_timer_head(%rip)\n movq $1,32(%rbx)\n.Lclsl7:\n call __pir_lock_rel\n.Lclsl8:\n xor %eax,%eax\n xor %edx,%edx\n pop %r12\n pop %rbx\n ret\n.Lclsl9:\n mov 8(%rbx),%rax\n mov $1,%rdx\n pop %r12\n pop %rbx\n ret\n__pir_task_poll:\n cmpq $0,24(%rdi)\n je .Lcltp1\n mov 16(%rdi),%rax\n mov $1,%rdx\n ret\n.Lcltp1:\n push %rbx\n push %r12\n mov %rdi,%rbx\n mov %rsi,%r12\n call __pir_lock_acq\n cmpq $0,24(%rbx)\n jne .Lcltp9\n mov 56(%rbx),%rax\n.Lcltp2:\n test %rax,%rax\n je .Lcltp3\n cmp %r12,(%rax)\n je .Lcltp8\n mov 8(%rax),%rax\n jmp .Lcltp2\n.Lcltp3:\n mov $16,%rdi\n call __pir_alloc\n mov %r12,(%rax)\n mov 56(%rbx),%rcx\n mov %rcx,8(%rax)\n mov %rax,56(%rbx)\n.Lcltp8:\n call __pir_lock_rel\n xor %eax,%eax\n xor %edx,%edx\n pop %r12\n pop %rbx\n ret\n.Lcltp9:\n call __pir_lock_rel\n mov 16(%rbx),%rax\n mov $1,%rdx\n pop %r12\n pop %rbx\n ret\n__pir_spawn_task:\n push %rbx\n push %r12\n push %r13\n mov %rdi,%rbx\n mov %rsi,%r12\n mov $80,%rdi\n call __pir_alloc\n mov %rax,%r13\n mov %rbx,(%r13)\n mov %r12,8(%r13)\n movq $0,16(%r13)\n movq $0,24(%r13)\n movq $0,32(%r13)\n movq $0,40(%r13)\n movq $0,48(%r13)\n movq $0,56(%r13)\n movq $0,64(%r13)\n movq $0,72(%r13)\n mov %r13,%rdi\n call __pir_wake\n mov %r13,%rax\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_exec_step:\n push %rbx\n push %r12\n push %r13\n call __pir_lock_acq\n mov __pir_ready_len(%rip),%r12\n.Lcles1:\n test %r12,%r12\n je .Lcles8\n mov __pir_ready_head(%rip),%rbx\n test %rbx,%rbx\n je .Lcles8\n mov 40(%rbx),%rax\n mov %rax,__pir_ready_head(%rip)\n test %rax,%rax\n jne .Lcles2\n mov %rax,__pir_ready_tail(%rip)\n.Lcles2:\n mov __pir_ready_len(%rip),%rax\n sub $1,%rax\n mov %rax,__pir_ready_len(%rip)\n movq $0,40(%rbx)\n cmpq $0,24(%rbx)\n jne .Lcles3\n cmpq $0,48(%rbx)\n jne .Lcles4\n jmp .Lcles5\n.Lcles3:\n movq $0,32(%rbx)\n sub $1,%r12\n jmp .Lcles1\n.Lcles4:\n mov __pir_ready_tail(%rip),%rax\n test %rax,%rax\n je .Lcles41\n mov %rbx,40(%rax)\n jmp .Lcles42\n.Lcles41:\n mov %rbx,__pir_ready_head(%rip)\n.Lcles42:\n mov %rbx,__pir_ready_tail(%rip)\n mov __pir_ready_len(%rip),%rax\n add $1,%rax\n mov %rax,__pir_ready_len(%rip)\n sub $1,%r12\n jmp .Lcles1\n.Lcles5:\n movq $0,32(%rbx)\n movq $1,48(%rbx)\n call __pir_lock_rel\n mov 8(%rbx),%rdi\n mov %rbx,%rsi\n mov (%rbx),%rax\n call *%rax\n movq $0,48(%rbx)\n cmpq $0,72(%rbx)\n jne .Lcles9\n test %rdx,%rdx\n je .Lcles9\n mov %rax,16(%rbx)\n movq $1,24(%rbx)\n call __pir_lock_acq\n mov 56(%rbx),%r13\n movq $0,56(%rbx)\n call __pir_lock_rel\n.Lcles6:\n test %r13,%r13\n je .Lcles9\n mov 8(%r13),%r12\n mov (%r13),%rdi\n call __pir_wake\n mov %r12,%r13\n jmp .Lcles6\n.Lcles8:\n call __pir_lock_rel\n xor %eax,%eax\n pop %r13\n pop %r12\n pop %rbx\n ret\n.Lcles9:\n mov $1,%rax\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_timers_wake_nb:\n xor %edi,%edi\n jmp .Lcltw0\n__pir_timers_wake:\n mov $1,%rdi\n.Lcltw0:\n push %rbx\n push %r12\n push %r13\n push %r14\n push %r15\n push %rbp\n mov %rdi,%rbp\n call __pir_now_ms\n mov %rax,%r12\n xor %r13,%r13\n mov $-1,%r14\n call __pir_lock_acq\n lea __pir_timer_head(%rip),%rbx\n.Lcltw1:\n mov (%rbx),%r15\n test %r15,%r15\n je .Lcltw5\n mov (%r15),%rax\n cmp %rax,%r12\n jge .Lcltw2\n cmp $-1,%r14\n je .Lcltw3\n cmp %rax,%r14\n jle .Lcltw4\n.Lcltw3:\n mov %rax,%r14\n.Lcltw4:\n lea 24(%r15),%rbx\n jmp .Lcltw1\n.Lcltw2:\n mov 24(%r15),%rax\n mov %rax,(%rbx)\n movq $0,32(%r15)\n mov %r13,24(%r15)\n mov %r15,%r13\n jmp .Lcltw1\n.Lcltw5:\n call __pir_lock_rel\n test %r13,%r13\n je .Lcltw6\n.Lcltw7:\n test %r13,%r13\n je .Lcltw9\n mov 24(%r13),%r15\n mov 16(%r13),%rdi\n call __pir_wake\n mov %r15,%r13\n jmp .Lcltw7\n.Lcltw6:\n test %rbp,%rbp\n je .Lcltw8\n cmp $-1,%r14\n je .Lcltw8\n lea __runtime_cells(%rip),%rax\n cmpq $0,4424(%rax)\n je .Lcltw61\n mov %r14,4432(%rax)\n jmp .Lcltw9\n.Lcltw61:\n mov %r14,%rax\n sub %r12,%rax\n cmp $0,%rax\n jle .Lcltw9\n sub $32,%rsp\n cqo\n mov $1000,%rcx\n idiv %rcx\n mov %rax,(%rsp)\n mov %rdx,%rax\n imul $1000000,%rax\n mov %rax,8(%rsp)\n mov %rsp,%rdi\n mov $0,%rsi\n mov $35,%rax\n syscall\n add $32,%rsp\n.Lcltw9:\n mov $1,%rax\n pop %rbp\n pop %r15\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n ret\n.Lcltw8:\n xor %eax,%eax\n pop %rbp\n pop %r15\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_block_task:\n push %rbx\n mov %rdi,%rbx\n.Lclbt1:\n cmpq $0,24(%rbx)\n jne .Lclbt9\n cmpq $0,__pir_timer_head(%rip)\n je .Lclbt2\n call __pir_timers_wake_nb\n.Lclbt2:\n call __pir_exec_step\n test %rax,%rax\n jne .Lclbt1\n call __pir_timers_wake\n test %rax,%rax\n jne .Lclbt1\n jmp .Ltrap101\n.Lclbt9:\n mov 16(%rbx),%rax\n pop %rbx\n ret\n__pir_block_on:\n call __pir_spawn_task\n mov %rax,%rdi\n jmp __pir_block_task\n__pir_deep_cancel:\n test %rdi,%rdi\n je .Lcldc9\n test %rsi,%rsi\n je .Lcldc9\n push %rbx\n push %r12\n push %r13\n push %r14\n mov %rdi,%rbx\n mov %rsi,%r12\n mov %rdx,%r13\n lea __pir_task_poll(%rip),%rax\n cmp %rax,%rbx\n jne .Lcldc1\n mov %r12,%rdi\n mov %r13,%rsi\n call __pir_cancel_task\n jmp .Lcldc8\n.Lcldc1:\n lea __pir_select_poll(%rip),%rax\n cmp %rax,%rbx\n jne .Lcldc2\n cmpq $0,8(%r12)\n jne .Lcldc8\n movq $2,8(%r12)\n xor %r14,%r14\n.Lcldc11:\n cmp (%r12),%r14\n jae .Lcldc8\n mov %r14,%rax\n shl $4,%rax\n mov 24(%r12,%rax),%rdi\n mov 32(%r12,%rax),%rsi\n mov %r13,%rdx\n call __pir_deep_cancel\n inc %r14\n jmp .Lcldc11\n.Lcldc2:\n lea __pir_ready_poll(%rip),%rax\n cmp %rax,%rbx\n je .Lcldc8\n lea __pir_yield_poll(%rip),%rax\n cmp %rax,%rbx\n je .Lcldc8\n lea __pir_sleep_poll(%rip),%rax\n cmp %rax,%rbx\n jne .Lcldc3\n cmpq $0,32(%r12)\n je .Lcldc8\n call __pir_lock_acq\n cmpq $0,32(%r12)\n je .Lcldc22\n lea __pir_timer_head(%rip),%rbx\n.Lcldc21:\n mov (%rbx),%rax\n test %rax,%rax\n je .Lcldc22\n cmp %r12,%rax\n je .Lcldc23\n lea 24(%rax),%rbx\n jmp .Lcldc21\n.Lcldc23:\n mov 24(%r12),%rax\n mov %rax,(%rbx)\n.Lcldc22:\n movq $0,32(%r12)\n movq $0,24(%r12)\n call __pir_lock_rel\n jmp .Lcldc8\n.Lcldc3:\n cmpq $851201,40(%r12)\n jne .Lcldc8\n cmpq $0,48(%r12)\n jne .Lcldc8\n movq $1,48(%r12)\n mov 8(%r12),%rdi\n mov 16(%r12),%rsi\n movq $0,8(%r12)\n movq $0,16(%r12)\n mov %r13,%rdx\n call __pir_deep_cancel\n.Lcldc8:\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n.Lcldc9:\n ret\n__pir_cancel_task:\n test %rdi,%rdi\n je .Lclct0\n push %rbx\n push %r12\n push %r13\n mov %rdi,%rbx\n mov %rsi,%r13\n call __pir_lock_acq\n cmpq $0,24(%rbx)\n jne .Lclct8\n movq $1,72(%rbx)\n movq $-1,16(%rbx)\n movq $2,24(%rbx)\n mov 56(%rbx),%r12\n movq $0,56(%rbx)\n call __pir_lock_rel\n mov (%rbx),%rdi\n mov 8(%rbx),%rsi\n mov %r13,%rdx\n call __pir_deep_cancel\n.Lclct1:\n test %r12,%r12\n je .Lclct9\n mov 8(%r12),%rax\n push %rax\n mov (%r12),%rdi\n cmp %r13,%rdi\n je .Lclct2\n call __pir_wake\n.Lclct2:\n pop %r12\n jmp .Lclct1\n.Lclct9:\n mov $1,%rax\n pop %r13\n pop %r12\n pop %rbx\n ret\n.Lclct8:\n call __pir_lock_rel\n xor %eax,%eax\n pop %r13\n pop %r12\n pop %rbx\n ret\n.Lclct0:\n xor %eax,%eax\n ret\n__pir_select_poll:\n push %rbx\n push %r12\n push %r13\n push %r14\n push %r15\n mov %rdi,%rbx\n mov %rsi,%r12\n cmpq $1,8(%rbx)\n je .LclseR\n cmpq $2,8(%rbx)\n je .LclseC\n xor %r14,%r14\n.Lclse1:\n cmp (%rbx),%r14\n jae .LclseP\n mov %r14,%rax\n shl $4,%rax\n mov 32(%rbx,%rax),%rdi\n mov %r12,%rsi\n mov 24(%rbx,%rax),%rax\n call *%rax\n test %rdx,%rdx\n jne .LclseW\n inc %r14\n jmp .Lclse1\n.LclseW:\n mov %rax,16(%rbx)\n movq $1,8(%rbx)\n mov %rax,%r15\n mov %r14,%r13\n xor %r14,%r14\n.Lclse2:\n cmp (%rbx),%r14\n jae .LclseR\n cmp %r13,%r14\n je .Lclse3\n mov %r14,%rax\n shl $4,%rax\n mov 24(%rbx,%rax),%rdi\n mov 32(%rbx,%rax),%rsi\n mov %r12,%rdx\n call __pir_deep_cancel\n.Lclse3:\n inc %r14\n jmp .Lclse2\n.LclseR:\n mov 16(%rbx),%rax\n mov $1,%rdx\n jmp .Lclse9\n.LclseC:\n mov $-1,%rax\n mov $1,%rdx\n jmp .Lclse9\n.LclseP:\n xor %eax,%eax\n xor %edx,%edx\n.Lclse9:\n pop %r15\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_tramp0:\n mov %rdi,%rax\n jmp *%rax\n__pir_tramp1:\n mov %rdi,%rax\n mov %rsi,%rdi\n jmp *%rax\n__pir_tramp2:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n jmp *%rax\n__pir_tramp3:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n mov %rcx,%rdx\n jmp *%rax\n__pir_tramp4:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n mov %rcx,%rdx\n mov %r8,%rcx\n jmp *%rax\n__pir_tramp5:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n mov %rcx,%rdx\n mov %r8,%rcx\n mov %r9,%r8\n jmp *%rax\n__pir_tramp6:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n mov %rcx,%rdx\n mov %r8,%rcx\n mov %r9,%r8\n mov 8(%rsp),%r9\n jmp *%rax\n.section .data\n.weak pthread_create\n.weak pthread_attr_init\n.weak pthread_attr_setstacksize\n.weak pthread_attr_destroy\n__pir_pthread_syms: .quad pthread_create\n.quad pthread_attr_init\n.quad pthread_attr_setstacksize\n.quad pthread_attr_destroy\n.text\n"
s_header_ffi: .asciz ".text\n.globl _start\n_start:\n mov (%rsp),%rax\n mov %rax,__argc(%rip)\n lea 8(%rsp),%rax\n mov %rax,__argv(%rip)\n call main\n mov %rax,%rdi\n mov $231,%rax\n syscall\n.section .bss\n.globl __argc\n.globl __argv\n.globl __runtime_cells\n__argc: .quad 0\n__argv: .quad 0\n__pir_cur: .quad 0\n__pir_end: .quad 0\n__pir_lock: .quad 0\n__pir_ready_head: .quad 0\n__pir_ready_tail: .quad 0\n__pir_ready_len: .quad 0\n__pir_timer_head: .quad 0\n__pir_exec_lock: .quad 0\n__pir_cleanup_head: .quad 0\n__pir_cleanup_lock: .quad 0\n__pir_handler_head: .quad 0\n__pir_handler_lock: .quad 0\n__pir_node_freelist: .quad 0\n__pir_node_cur: .quad 0\n__pir_node_end: .quad 0\n__pir_tls_on: .quad 0\n__pir_tls_main: .quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n__runtime_cells: .quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.text\n.Ltrap101:\n mov $1,%rax\n mov $2,%rdi\n lea .Ltrapmsg(%rip),%rsi\n mov $357,%rdx\n syscall\n mov $101,%rdi\n mov $231,%rax\n syscall\n__pir_alloc:\n push %rbx\n push %r12\n mov %rdi,%rbx\n lea __pir_lock(%rip),%rdi\n mov $6,%rsi\n xor %rdx,%rdx\n xor %r10,%r10\n mov $202,%rax\n syscall\n mov __pir_cur(%rip),%r12\n mov __pir_end(%rip),%rax\n sub %r12,%rax\n cmp %rbx,%rax\n jae __pir_alloc_have\n xor %rdi,%rdi\n mov $12,%rax\n syscall\n mov %rax,%r12\n mov %r12,%rdi\n add %rbx,%rdi\n add $1048576,%rdi\n mov $12,%rax\n syscall\n cmp %rdi,%rax\n jb .Ltrap101\n mov %rax,__pir_end(%rip)\n__pir_alloc_have:\n mov %r12,%rax\n add %rbx,%r12\n mov %r12,__pir_cur(%rip)\n push %rax\n lea __pir_lock(%rip),%rdi\n mov $7,%rsi\n xor %rdx,%rdx\n xor %r10,%r10\n mov $202,%rax\n syscall\n pop %rax\n pop %r12\n pop %rbx\n ret\n__pir_lock_acq:\n mov $1,%rax\n lock xchg %rax,__pir_exec_lock(%rip)\n test %rax,%rax\n je .Lcllk1\n pause\n jmp __pir_lock_acq\n.Lcllk1:\n ret\n__pir_lock_rel:\n xor %eax,%eax\n mov %rax,__pir_exec_lock(%rip)\n ret\n__pir_wake:\n test %rdi,%rdi\n je .Lclw9\n push %rbx\n mov %rdi,%rbx\n call __pir_lock_acq\n cmpq $0,24(%rbx)\n jne .Lclw8\n cmpq $0,32(%rbx)\n jne .Lclw8\n movq $1,32(%rbx)\n movq $0,40(%rbx)\n mov __pir_ready_tail(%rip),%rax\n test %rax,%rax\n je .Lclw1\n mov %rbx,40(%rax)\n jmp .Lclw2\n.Lclw1:\n mov %rbx,__pir_ready_head(%rip)\n.Lclw2:\n mov %rbx,__pir_ready_tail(%rip)\n mov __pir_ready_len(%rip),%rax\n add $1,%rax\n mov %rax,__pir_ready_len(%rip)\n.Lclw8:\n call __pir_lock_rel\n pop %rbx\n.Lclw9:\n ret\n__pir_ready_poll:\n mov (%rdi),%rax\n mov $1,%rdx\n ret\n__pir_yield_poll:\n cmpq $0,(%rdi)\n jne .Lcly1\n movq $1,(%rdi)\n mov %rsi,%rdi\n call __pir_wake\n xor %eax,%eax\n xor %edx,%edx\n ret\n.Lcly1:\n xor %eax,%eax\n mov $1,%rdx\n ret\n__pir_now_ms:\n lea __runtime_cells(%rip),%rax\n cmpq $0,4424(%rax)\n je .Lclnow1\n mov 4432(%rax),%rax\n ret\n.Lclnow1:\n push %rbx\n sub $32,%rsp\n mov $1,%rdi\n mov %rsp,%rsi\n mov $228,%rax\n syscall\n mov (%rsp),%rbx\n imul $1000,%rbx\n mov 8(%rsp),%rax\n cqo\n mov $1000000,%rcx\n idiv %rcx\n add %rbx,%rax\n add $32,%rsp\n pop %rbx\n ret\n__pir_sleep_poll:\n push %rbx\n push %r12\n mov %rdi,%rbx\n mov %rsi,%r12\n cmpq $0,(%rbx)\n jne .Lclsl1\n call __pir_now_ms\n add 8(%rbx),%rax\n mov %rax,(%rbx)\n.Lclsl1:\n call __pir_now_ms\n cmp (%rbx),%rax\n jge .Lclsl9\n mov %r12,16(%rbx)\n cmpq $0,32(%rbx)\n jne .Lclsl8\n call __pir_lock_acq\n cmpq $0,32(%rbx)\n jne .Lclsl7\n mov __pir_timer_head(%rip),%rax\n mov %rax,24(%rbx)\n mov %rbx,__pir_timer_head(%rip)\n movq $1,32(%rbx)\n.Lclsl7:\n call __pir_lock_rel\n.Lclsl8:\n xor %eax,%eax\n xor %edx,%edx\n pop %r12\n pop %rbx\n ret\n.Lclsl9:\n mov 8(%rbx),%rax\n mov $1,%rdx\n pop %r12\n pop %rbx\n ret\n__pir_task_poll:\n cmpq $0,24(%rdi)\n je .Lcltp1\n mov 16(%rdi),%rax\n mov $1,%rdx\n ret\n.Lcltp1:\n push %rbx\n push %r12\n mov %rdi,%rbx\n mov %rsi,%r12\n call __pir_lock_acq\n cmpq $0,24(%rbx)\n jne .Lcltp9\n mov 56(%rbx),%rax\n.Lcltp2:\n test %rax,%rax\n je .Lcltp3\n cmp %r12,(%rax)\n je .Lcltp8\n mov 8(%rax),%rax\n jmp .Lcltp2\n.Lcltp3:\n mov $16,%rdi\n call __pir_alloc\n mov %r12,(%rax)\n mov 56(%rbx),%rcx\n mov %rcx,8(%rax)\n mov %rax,56(%rbx)\n.Lcltp8:\n call __pir_lock_rel\n xor %eax,%eax\n xor %edx,%edx\n pop %r12\n pop %rbx\n ret\n.Lcltp9:\n call __pir_lock_rel\n mov 16(%rbx),%rax\n mov $1,%rdx\n pop %r12\n pop %rbx\n ret\n__pir_spawn_task:\n push %rbx\n push %r12\n push %r13\n mov %rdi,%rbx\n mov %rsi,%r12\n mov $80,%rdi\n call __pir_alloc\n mov %rax,%r13\n mov %rbx,(%r13)\n mov %r12,8(%r13)\n movq $0,16(%r13)\n movq $0,24(%r13)\n movq $0,32(%r13)\n movq $0,40(%r13)\n movq $0,48(%r13)\n movq $0,56(%r13)\n movq $0,64(%r13)\n movq $0,72(%r13)\n mov %r13,%rdi\n call __pir_wake\n mov %r13,%rax\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_exec_step:\n push %rbx\n push %r12\n push %r13\n call __pir_lock_acq\n mov __pir_ready_len(%rip),%r12\n.Lcles1:\n test %r12,%r12\n je .Lcles8\n mov __pir_ready_head(%rip),%rbx\n test %rbx,%rbx\n je .Lcles8\n mov 40(%rbx),%rax\n mov %rax,__pir_ready_head(%rip)\n test %rax,%rax\n jne .Lcles2\n mov %rax,__pir_ready_tail(%rip)\n.Lcles2:\n mov __pir_ready_len(%rip),%rax\n sub $1,%rax\n mov %rax,__pir_ready_len(%rip)\n movq $0,40(%rbx)\n cmpq $0,24(%rbx)\n jne .Lcles3\n cmpq $0,48(%rbx)\n jne .Lcles4\n jmp .Lcles5\n.Lcles3:\n movq $0,32(%rbx)\n sub $1,%r12\n jmp .Lcles1\n.Lcles4:\n mov __pir_ready_tail(%rip),%rax\n test %rax,%rax\n je .Lcles41\n mov %rbx,40(%rax)\n jmp .Lcles42\n.Lcles41:\n mov %rbx,__pir_ready_head(%rip)\n.Lcles42:\n mov %rbx,__pir_ready_tail(%rip)\n mov __pir_ready_len(%rip),%rax\n add $1,%rax\n mov %rax,__pir_ready_len(%rip)\n sub $1,%r12\n jmp .Lcles1\n.Lcles5:\n movq $0,32(%rbx)\n movq $1,48(%rbx)\n call __pir_lock_rel\n mov 8(%rbx),%rdi\n mov %rbx,%rsi\n mov (%rbx),%rax\n call *%rax\n movq $0,48(%rbx)\n cmpq $0,72(%rbx)\n jne .Lcles9\n test %rdx,%rdx\n je .Lcles9\n mov %rax,16(%rbx)\n movq $1,24(%rbx)\n call __pir_lock_acq\n mov 56(%rbx),%r13\n movq $0,56(%rbx)\n call __pir_lock_rel\n.Lcles6:\n test %r13,%r13\n je .Lcles9\n mov 8(%r13),%r12\n mov (%r13),%rdi\n call __pir_wake\n mov %r12,%r13\n jmp .Lcles6\n.Lcles8:\n call __pir_lock_rel\n xor %eax,%eax\n pop %r13\n pop %r12\n pop %rbx\n ret\n.Lcles9:\n mov $1,%rax\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_timers_wake_nb:\n xor %edi,%edi\n jmp .Lcltw0\n__pir_timers_wake:\n mov $1,%rdi\n.Lcltw0:\n push %rbx\n push %r12\n push %r13\n push %r14\n push %r15\n push %rbp\n mov %rdi,%rbp\n call __pir_now_ms\n mov %rax,%r12\n xor %r13,%r13\n mov $-1,%r14\n call __pir_lock_acq\n lea __pir_timer_head(%rip),%rbx\n.Lcltw1:\n mov (%rbx),%r15\n test %r15,%r15\n je .Lcltw5\n mov (%r15),%rax\n cmp %rax,%r12\n jge .Lcltw2\n cmp $-1,%r14\n je .Lcltw3\n cmp %rax,%r14\n jle .Lcltw4\n.Lcltw3:\n mov %rax,%r14\n.Lcltw4:\n lea 24(%r15),%rbx\n jmp .Lcltw1\n.Lcltw2:\n mov 24(%r15),%rax\n mov %rax,(%rbx)\n movq $0,32(%r15)\n mov %r13,24(%r15)\n mov %r15,%r13\n jmp .Lcltw1\n.Lcltw5:\n call __pir_lock_rel\n test %r13,%r13\n je .Lcltw6\n.Lcltw7:\n test %r13,%r13\n je .Lcltw9\n mov 24(%r13),%r15\n mov 16(%r13),%rdi\n call __pir_wake\n mov %r15,%r13\n jmp .Lcltw7\n.Lcltw6:\n test %rbp,%rbp\n je .Lcltw8\n cmp $-1,%r14\n je .Lcltw8\n lea __runtime_cells(%rip),%rax\n cmpq $0,4424(%rax)\n je .Lcltw61\n mov %r14,4432(%rax)\n jmp .Lcltw9\n.Lcltw61:\n mov %r14,%rax\n sub %r12,%rax\n cmp $0,%rax\n jle .Lcltw9\n sub $32,%rsp\n cqo\n mov $1000,%rcx\n idiv %rcx\n mov %rax,(%rsp)\n mov %rdx,%rax\n imul $1000000,%rax\n mov %rax,8(%rsp)\n mov %rsp,%rdi\n mov $0,%rsi\n mov $35,%rax\n syscall\n add $32,%rsp\n.Lcltw9:\n mov $1,%rax\n pop %rbp\n pop %r15\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n ret\n.Lcltw8:\n xor %eax,%eax\n pop %rbp\n pop %r15\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_block_task:\n push %rbx\n mov %rdi,%rbx\n.Lclbt1:\n cmpq $0,24(%rbx)\n jne .Lclbt9\n cmpq $0,__pir_timer_head(%rip)\n je .Lclbt2\n call __pir_timers_wake_nb\n.Lclbt2:\n call __pir_exec_step\n test %rax,%rax\n jne .Lclbt1\n call __pir_timers_wake\n test %rax,%rax\n jne .Lclbt1\n jmp .Ltrap101\n.Lclbt9:\n mov 16(%rbx),%rax\n pop %rbx\n ret\n__pir_block_on:\n call __pir_spawn_task\n mov %rax,%rdi\n jmp __pir_block_task\n__pir_deep_cancel:\n test %rdi,%rdi\n je .Lcldc9\n test %rsi,%rsi\n je .Lcldc9\n push %rbx\n push %r12\n push %r13\n push %r14\n mov %rdi,%rbx\n mov %rsi,%r12\n mov %rdx,%r13\n lea __pir_task_poll(%rip),%rax\n cmp %rax,%rbx\n jne .Lcldc1\n mov %r12,%rdi\n mov %r13,%rsi\n call __pir_cancel_task\n jmp .Lcldc8\n.Lcldc1:\n lea __pir_select_poll(%rip),%rax\n cmp %rax,%rbx\n jne .Lcldc2\n cmpq $0,8(%r12)\n jne .Lcldc8\n movq $2,8(%r12)\n xor %r14,%r14\n.Lcldc11:\n cmp (%r12),%r14\n jae .Lcldc8\n mov %r14,%rax\n shl $4,%rax\n mov 24(%r12,%rax),%rdi\n mov 32(%r12,%rax),%rsi\n mov %r13,%rdx\n call __pir_deep_cancel\n inc %r14\n jmp .Lcldc11\n.Lcldc2:\n lea __pir_ready_poll(%rip),%rax\n cmp %rax,%rbx\n je .Lcldc8\n lea __pir_yield_poll(%rip),%rax\n cmp %rax,%rbx\n je .Lcldc8\n lea __pir_sleep_poll(%rip),%rax\n cmp %rax,%rbx\n jne .Lcldc3\n cmpq $0,32(%r12)\n je .Lcldc8\n call __pir_lock_acq\n cmpq $0,32(%r12)\n je .Lcldc22\n lea __pir_timer_head(%rip),%rbx\n.Lcldc21:\n mov (%rbx),%rax\n test %rax,%rax\n je .Lcldc22\n cmp %r12,%rax\n je .Lcldc23\n lea 24(%rax),%rbx\n jmp .Lcldc21\n.Lcldc23:\n mov 24(%r12),%rax\n mov %rax,(%rbx)\n.Lcldc22:\n movq $0,32(%r12)\n movq $0,24(%r12)\n call __pir_lock_rel\n jmp .Lcldc8\n.Lcldc3:\n cmpq $851201,40(%r12)\n jne .Lcldc8\n cmpq $0,48(%r12)\n jne .Lcldc8\n movq $1,48(%r12)\n mov 8(%r12),%rdi\n mov 16(%r12),%rsi\n movq $0,8(%r12)\n movq $0,16(%r12)\n mov %r13,%rdx\n call __pir_deep_cancel\n.Lcldc8:\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n.Lcldc9:\n ret\n__pir_cancel_task:\n test %rdi,%rdi\n je .Lclct0\n push %rbx\n push %r12\n push %r13\n mov %rdi,%rbx\n mov %rsi,%r13\n call __pir_lock_acq\n cmpq $0,24(%rbx)\n jne .Lclct8\n movq $1,72(%rbx)\n movq $-1,16(%rbx)\n movq $2,24(%rbx)\n mov 56(%rbx),%r12\n movq $0,56(%rbx)\n call __pir_lock_rel\n mov (%rbx),%rdi\n mov 8(%rbx),%rsi\n mov %r13,%rdx\n call __pir_deep_cancel\n.Lclct1:\n test %r12,%r12\n je .Lclct9\n mov 8(%r12),%rax\n push %rax\n mov (%r12),%rdi\n cmp %r13,%rdi\n je .Lclct2\n call __pir_wake\n.Lclct2:\n pop %r12\n jmp .Lclct1\n.Lclct9:\n mov $1,%rax\n pop %r13\n pop %r12\n pop %rbx\n ret\n.Lclct8:\n call __pir_lock_rel\n xor %eax,%eax\n pop %r13\n pop %r12\n pop %rbx\n ret\n.Lclct0:\n xor %eax,%eax\n ret\n__pir_select_poll:\n push %rbx\n push %r12\n push %r13\n push %r14\n push %r15\n mov %rdi,%rbx\n mov %rsi,%r12\n cmpq $1,8(%rbx)\n je .LclseR\n cmpq $2,8(%rbx)\n je .LclseC\n xor %r14,%r14\n.Lclse1:\n cmp (%rbx),%r14\n jae .LclseP\n mov %r14,%rax\n shl $4,%rax\n mov 32(%rbx,%rax),%rdi\n mov %r12,%rsi\n mov 24(%rbx,%rax),%rax\n call *%rax\n test %rdx,%rdx\n jne .LclseW\n inc %r14\n jmp .Lclse1\n.LclseW:\n mov %rax,16(%rbx)\n movq $1,8(%rbx)\n mov %rax,%r15\n mov %r14,%r13\n xor %r14,%r14\n.Lclse2:\n cmp (%rbx),%r14\n jae .LclseR\n cmp %r13,%r14\n je .Lclse3\n mov %r14,%rax\n shl $4,%rax\n mov 24(%rbx,%rax),%rdi\n mov 32(%rbx,%rax),%rsi\n mov %r12,%rdx\n call __pir_deep_cancel\n.Lclse3:\n inc %r14\n jmp .Lclse2\n.LclseR:\n mov 16(%rbx),%rax\n mov $1,%rdx\n jmp .Lclse9\n.LclseC:\n mov $-1,%rax\n mov $1,%rdx\n jmp .Lclse9\n.LclseP:\n xor %eax,%eax\n xor %edx,%edx\n.Lclse9:\n pop %r15\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_tramp0:\n mov %rdi,%rax\n jmp *%rax\n__pir_tramp1:\n mov %rdi,%rax\n mov %rsi,%rdi\n jmp *%rax\n__pir_tramp2:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n jmp *%rax\n__pir_tramp3:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n mov %rcx,%rdx\n jmp *%rax\n__pir_tramp4:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n mov %rcx,%rdx\n mov %r8,%rcx\n jmp *%rax\n__pir_tramp5:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n mov %rcx,%rdx\n mov %r8,%rcx\n mov %r9,%r8\n jmp *%rax\n__pir_tramp6:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n mov %rcx,%rdx\n mov %r8,%rcx\n mov %r9,%r8\n mov 8(%rsp),%r9\n jmp *%rax\n.section .data\n.weak pthread_create\n.weak pthread_attr_init\n.weak pthread_attr_setstacksize\n.weak pthread_attr_destroy\n__pir_pthread_syms: .quad pthread_create\n.quad pthread_attr_init\n.quad pthread_attr_setstacksize\n.quad pthread_attr_destroy\n.text\n"
s_panic_runtime: .asciz "__pir_cl_acq:\n mov $1,%rax\n lock xchg %rax,__pir_cleanup_lock(%rip)\n test %rax,%rax\n je .Lpncl1\n pause\n jmp __pir_cl_acq\n.Lpncl1:\n ret\n__pir_cl_rel:\n xor %eax,%eax\n mov %rax,__pir_cleanup_lock(%rip)\n ret\n__pir_hl_acq:\n mov $1,%rax\n lock xchg %rax,__pir_handler_lock(%rip)\n test %rax,%rax\n je .Lpnhl1\n pause\n jmp __pir_hl_acq\n.Lpnhl1:\n ret\n__pir_hl_rel:\n xor %eax,%eax\n mov %rax,__pir_handler_lock(%rip)\n ret\n__pir_gettid:\n cmpq $0,__pir_tls_on(%rip)\n je .Lpgt1\n.byte 100,72,139,4,37,8,0,0,0\n test %rax,%rax\n jne .Lpgt2\n mov $186,%rax\n syscall\n.byte 100,72,137,4,37,8,0,0,0\n.Lpgt2:\n ret\n.Lpgt1:\n mov $186,%rax\n syscall\n ret\n__pir_node_alloc:\n mov __pir_node_freelist(%rip),%rax\n test %rax,%rax\n je .Lpnna1\n mov (%rax),%rcx\n mov %rcx,__pir_node_freelist(%rip)\n ret\n.Lpnna1:\n mov __pir_node_cur(%rip),%rax\n mov __pir_node_end(%rip),%rcx\n cmp %rcx,%rax\n jae .Lpnna3\n lea 48(%rax),%rcx\n mov %rcx,__pir_node_cur(%rip)\n ret\n.Lpnna3:\n push %rbx\n xor %edi,%edi\n mov $16777216,%rsi\n mov $3,%rdx\n mov $34,%r10\n mov $-1,%r8\n xor %r9,%r9\n mov $9,%rax\n syscall\n cmp $0,%rax\n jl .Lpnna9\n mov %rax,%rbx\n lea 48(%rax),%rcx\n mov %rcx,__pir_node_cur(%rip)\n lea 16777216(%rax),%rcx\n mov %rcx,__pir_node_end(%rip)\n mov %rbx,%rax\n pop %rbx\n ret\n.Lpnna9:\n jmp .Ltrap101\n__pir_node_free:\n mov __pir_node_freelist(%rip),%rax\n mov %rax,(%rdi)\n mov %rdi,__pir_node_freelist(%rip)\n ret\n__pir_cleanup_push:\n push %rbx\n push %r12\n push %r13\n push %r14\n mov %rdi,%r12\n mov %rsi,%r13\n mov %rdx,%r14\n cmpq $0,__pir_tls_on(%rip)\n je .Lpnpg\n.byte 100,72,139,12,37,24,0,0,0\n test %rcx,%rcx\n je .Lpnpbump\n mov (%rcx),%rax\n.byte 100,72,137,4,37,24,0,0,0\n jmp .Lpnpfill\n.Lpnpbump:\n.byte 100,72,139,12,37,32,0,0,0\n.byte 100,72,139,4,37,40,0,0,0\n cmp %rax,%rcx\n jae .Lpnpmap\n lea 48(%rcx),%rax\n.byte 100,72,137,4,37,32,0,0,0\n jmp .Lpnpfill\n.Lpnpmap:\n xor %edi,%edi\n mov $16777216,%rsi\n mov $3,%rdx\n mov $34,%r10\n mov $-1,%r8\n xor %r9,%r9\n mov $9,%rax\n syscall\n cmp $0,%rax\n jl .Ltrap101\n mov %rax,%rbx\n lea 48(%rbx),%rax\n.byte 100,72,137,4,37,32,0,0,0\n lea 16777216(%rbx),%rax\n.byte 100,72,137,4,37,40,0,0,0\n mov %rbx,%rcx\n.Lpnpfill:\n.byte 100,72,139,4,37,8,0,0,0\n test %rax,%rax\n jne .Lpnptid\n push %rcx\n mov $186,%rax\n syscall\n pop %rcx\n.byte 100,72,137,4,37,8,0,0,0\n.Lpnptid:\n mov %rax,32(%rcx)\n mov %r12,8(%rcx)\n mov %r13,16(%rcx)\n mov %r14,24(%rcx)\n xor %eax,%eax\n test %r14,%r14\n je .Lpnpk1\n mov $1,%rax\n.Lpnpk1:\n mov %rax,40(%rcx)\n.byte 100,72,139,4,37,16,0,0,0\n mov %rax,(%rcx)\n.byte 100,72,137,12,37,16,0,0,0\n mov %rcx,%rax\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n ret\n.Lpnpg:\n call __pir_gettid\n mov %rax,%rbx\n call __pir_cl_acq\n push %rbx\n call __pir_node_alloc\n pop %rbx\n mov %rax,%rcx\n mov %rbx,32(%rcx)\n mov %r12,8(%rcx)\n mov %r13,16(%rcx)\n mov %r14,24(%rcx)\n xor %eax,%eax\n test %r14,%r14\n je .Lpnpush1\n mov $1,%rax\n.Lpnpush1:\n mov %rax,40(%rcx)\n mov __pir_cleanup_head(%rip),%rax\n mov %rax,(%rcx)\n mov %rcx,__pir_cleanup_head(%rip)\n mov %rcx,%rbx\n call __pir_cl_rel\n mov %rbx,%rax\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_cleanup_marker:\n xor %edi,%edi\n xor %esi,%esi\n xor %edx,%edx\n jmp __pir_cleanup_push\n__pir_cleanup_remove:\n push %rbx\n push %r12\n mov %rdi,%rbx\n cmpq $0,__pir_tls_on(%rip)\n je .Lpnrmg\n.byte 100,72,139,4,37,16,0,0,0\n cmp %rbx,%rax\n je .Lpnrmhead\n.Lpnrmt:\n test %rax,%rax\n je .Lpnrmdone\n mov (%rax),%rcx\n cmp %rbx,%rcx\n je .Lpnrmunlink\n mov %rcx,%rax\n jmp .Lpnrmt\n.Lpnrmunlink:\n mov (%rbx),%rcx\n mov %rcx,(%rax)\n jmp .Lpnrmfree\n.Lpnrmhead:\n mov (%rbx),%rax\n.byte 100,72,137,4,37,16,0,0,0\n.Lpnrmfree:\n.byte 100,72,139,4,37,24,0,0,0\n mov %rax,(%rbx)\n.byte 100,72,137,28,37,24,0,0,0\n.Lpnrmdone:\n pop %r12\n pop %rbx\n ret\n.Lpnrmg:\n call __pir_cl_acq\n lea __pir_cleanup_head(%rip),%r12\n.Lpnrm1:\n mov (%r12),%rax\n test %rax,%rax\n je .Lpnrm9\n cmp %rbx,%rax\n je .Lpnrm2\n mov %rax,%r12\n jmp .Lpnrm1\n.Lpnrm2:\n mov (%rbx),%rax\n mov %rax,(%r12)\n mov %rbx,%rdi\n call __pir_node_free\n.Lpnrm9:\n call __pir_cl_rel\n pop %r12\n pop %rbx\n ret\n__pir_handler_remove:\n push %rbx\n push %r12\n mov %rdi,%rbx\n call __pir_hl_acq\n lea __pir_handler_head(%rip),%r12\n.Lpnhr1:\n mov (%r12),%rax\n test %rax,%rax\n je .Lpnhr9\n cmp %rbx,%rax\n je .Lpnhr2\n mov %rax,%r12\n jmp .Lpnhr1\n.Lpnhr2:\n mov (%rbx),%rax\n mov %rax,(%r12)\n.Lpnhr9:\n call __pir_hl_rel\n pop %r12\n pop %rbx\n ret\n__pir_catch:\n push %rbp\n mov %rsp,%rbp\n push %rbx\n push %r12\n push %r13\n push %r14\n push %r15\n sub $160,%rsp\n lea 64(%rsp),%rbx\n mov %rdi,%r12\n mov %rsi,%r13\n mov %rdx,72(%rbx)\n lea 16(%rbp),%rax\n mov %rax,16(%rbx)\n mov (%rbp),%rax\n mov %rax,24(%rbx)\n mov -8(%rbp),%rax\n mov %rax,32(%rbx)\n mov -16(%rbp),%rax\n mov %rax,40(%rbx)\n mov -24(%rbp),%rax\n mov %rax,48(%rbx)\n mov -32(%rbp),%rax\n mov %rax,56(%rbx)\n mov -40(%rbp),%rax\n mov %rax,64(%rbx)\n movq $0,80(%rbx)\n call __pir_gettid\n mov %rax,8(%rbx)\n call __pir_hl_acq\n mov __pir_handler_head(%rip),%rax\n mov %rax,(%rbx)\n mov %rbx,__pir_handler_head(%rip)\n call __pir_hl_rel\n call __pir_cleanup_marker\n mov %rax,(%rsp)\n mov %r13,%rdi\n call *%r12\n mov %rax,%r12\n mov (%rsp),%rdi\n call __pir_cleanup_remove\n mov %rbx,%rdi\n call __pir_handler_remove\n mov %r12,%rax\n xor %edx,%edx\n add $160,%rsp\n pop %r15\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n pop %rbp\n ret\n__pir_panic_write:\n mov $1,%rax\n mov $2,%rdi\n syscall\n ret\n__pir_panic_print:\n push %rbx\n push %r12\n sub $64,%rsp\n mov %rdi,%rbx\n lea .Lpnmsg_en(%rip),%rsi\n mov $11,%rdx\n call __pir_panic_write\n mov %rbx,%rdi\n call __pir_panic_num\n lea .Lpnmsg_bn(%rip),%rsi\n mov $28,%rdx\n call __pir_panic_write\n mov %rbx,%rdi\n call __pir_panic_num\n lea .Lpnmsg_bl(%rip),%rsi\n mov $18,%rdx\n call __pir_panic_write\n mov %rbx,%rdi\n call __pir_panic_num\n lea .Lpnmsg_nl(%rip),%rsi\n mov $1,%rdx\n call __pir_panic_write\n add $64,%rsp\n pop %r12\n pop %rbx\n ret\n__pir_panic_num:\n push %rbx\n sub $48,%rsp\n mov %rdi,%rax\n lea 48(%rsp),%rbx\n test %rax,%rax\n jns .Lpnn1\n neg %rax\n.Lpnn1:\n mov $10,%rcx\n.Lpnn2:\n xor %edx,%edx\n div %rcx\n add $48,%rdx\n dec %rbx\n mov %dl,(%rbx)\n test %rax,%rax\n jne .Lpnn2\n cmpq $0,%rdi\n jge .Lpnn3\n dec %rbx\n mov $45,%dl\n mov %dl,(%rbx)\n.Lpnn3:\n lea 48(%rsp),%rdx\n sub %rbx,%rdx\n mov %rbx,%rsi\n call __pir_panic_write\n add $48,%rsp\n pop %rbx\n ret\n__pir_panic:\n sub $128,%rsp\n mov %rdi,96(%rsp)\n call __pir_panic_print\n call __pir_gettid\n mov %rax,104(%rsp)\n call __pir_hl_acq\n mov __pir_handler_head(%rip),%rax\n.Lpnpf1:\n test %rax,%rax\n je .Lpnpf9\n mov 104(%rsp),%rcx\n cmp %rcx,8(%rax)\n je .Lpnpf2\n mov (%rax),%rax\n jmp .Lpnpf1\n.Lpnpf2:\n cmpq $0,80(%rax)\n jne .Lpnpabort\n movq $1,80(%rax)\n mov %rax,112(%rsp)\n call __pir_hl_rel\n jmp .Lpnpunwind\n.Lpnpf9:\n call __pir_hl_rel\n movq $0,(%rsp)\n mov 104(%rsp),%rax\n mov %rax,8(%rsp)\n movq $1,80(%rsp)\n movq $0,112(%rsp)\n call __pir_hl_acq\n mov __pir_handler_head(%rip),%rcx\n mov %rcx,(%rsp)\n mov %rsp,%rcx\n mov %rcx,__pir_handler_head(%rip)\n call __pir_hl_rel\n.Lpnpunwind:\n cmpq $0,__pir_tls_on(%rip)\n je .Lpnpu1\n.Lpnut1:\n.byte 100,72,139,4,37,16,0,0,0\n test %rax,%rax\n je .Lpnpudone2\n mov (%rax),%rcx\n.byte 100,72,137,12,37,16,0,0,0\n mov %rax,120(%rsp)\n cmpq $2,40(%rax)\n je .Lpnutmarker\n cmpq $0,8(%rax)\n je .Lpnutmarker\n cmpq $1,40(%rax)\n je .Lpnutdrop\n mov 16(%rax),%rdi\n mov 8(%rax),%rax\n call *%rax\n jmp .Lpnutfree\n.Lpnutdrop:\n mov 120(%rsp),%rax\n mov 24(%rax),%rcx\n cmpq $0,(%rcx)\n je .Lpnutfree\n movq $0,(%rcx)\n mov 16(%rax),%rdi\n mov 8(%rax),%rax\n call *%rax\n.Lpnutfree:\n mov 120(%rsp),%rdi\n.byte 100,72,139,4,37,24,0,0,0\n mov %rax,(%rdi)\n.byte 100,72,137,60,37,24,0,0,0\n jmp .Lpnut1\n.Lpnutmarker:\n mov 120(%rsp),%rdi\n.byte 100,72,139,4,37,24,0,0,0\n mov %rax,(%rdi)\n.byte 100,72,137,60,37,24,0,0,0\n cmpq $0,112(%rsp)\n je .Lpnut1\n jmp .Lpnpudone2\n.Lpnpu1:\n call __pir_cl_acq\n lea __pir_cleanup_head(%rip),%rcx\n.Lpnpu2:\n mov (%rcx),%rax\n test %rax,%rax\n je .Lpnpudone\n mov 104(%rsp),%rdx\n cmp %rdx,32(%rax)\n jne .Lpnpunext\n mov (%rax),%rdx\n mov %rdx,(%rcx)\n mov %rax,120(%rsp)\n call __pir_cl_rel\n mov 120(%rsp),%rax\n cmpq $2,40(%rax)\n je .Lpnpumarker\n cmpq $1,40(%rax)\n je .Lpnpudrop\n mov 16(%rax),%rdi\n mov 8(%rax),%rax\n call *%rax\n jmp .Lpnpufree\n.Lpnpudrop:\n mov 120(%rsp),%rax\n mov 24(%rax),%rcx\n cmpq $0,(%rcx)\n je .Lpnpufree\n movq $0,(%rcx)\n mov 16(%rax),%rdi\n mov 8(%rax),%rax\n call *%rax\n.Lpnpufree:\n call __pir_cl_acq\n mov 120(%rsp),%rdi\n call __pir_node_free\n call __pir_cl_rel\n jmp .Lpnpu1\n.Lpnpunext:\n mov %rax,%rcx\n jmp .Lpnpu2\n.Lpnpumarker:\n call __pir_cl_acq\n mov 120(%rsp),%rdi\n call __pir_node_free\n call __pir_cl_rel\n cmpq $0,112(%rsp)\n je .Lpnpu1\n jmp .Lpnpudone2\n.Lpnpudone:\n call __pir_cl_rel\n.Lpnpudone2:\n cmpq $0,112(%rsp)\n je .Lpnpuexit\n mov 112(%rsp),%rdi\n call __pir_handler_remove\n mov 112(%rsp),%rcx\n mov 96(%rsp),%rax\n mov 72(%rcx),%r8\n mov 16(%rcx),%rdx\n mov 24(%rcx),%rbp\n mov 40(%rcx),%r12\n mov 48(%rcx),%r13\n mov 56(%rcx),%r14\n mov 64(%rcx),%r15\n mov 32(%rcx),%rbx\n mov %rdx,%rsp\n mov $1,%rdx\n jmp *%r8\n.Lpnpuexit:\n mov $101,%rdi\n mov $231,%rax\n syscall\n.Lpnpabort:\n call __pir_hl_rel\n mov $101,%rdi\n mov $231,%rax\n syscall\n.section .rodata\n.Lpnmsg_en:\n .byte 69,78,58,32,112,97,110,105,99,58,32\n.Lpnmsg_bn:\n .byte 10,66,78,58,32,224,166,170,224,167,141,224,166,175,224,166,190,224,166,168,224,166,191,224,166,149,58,32\n.Lpnmsg_bl:\n .byte 10,66,97,110,103,108,105,115,104,58,32,112,97,110,105,107,58,32\n.Lpnmsg_nl:\n .byte 10\n.Ltrapmsg:\n .byte 69,78,58,32,116,114,97,112,58,32,97,114,105,116,104,109,101,116,105,99,32,111,118,101,114,102,108,111,119,44,32,100,105,118,105,115,105,111,110,32,98,121,32,122,101,114,111,44,32,111,114,32,98,111,117,110,100,115,32,99,104,101,99,107,32,102,97,105,108,101,100,32,40,101,120,105,116,32,49,48,49,41,10,66,78,58,32,224,166,171,224,166,190,224,166,129,224,166,166,58,32,224,166,151,224,166,190,224,166,163,224,166,191,224,166,164,224,166,191,224,166,149,32,224,166,137,224,166,170,224,166,154,224,167,135,32,224,166,170,224,166,161,224,166,188,224,166,190,44,32,224,166,182,224,167,130,224,166,168,224,167,141,224,166,175,32,224,166,166,224,166,191,224,166,175,224,166,188,224,167,135,32,224,166,173,224,166,190,224,166,151,44,32,224,166,172,224,166,190,32,224,166,184,224,167,128,224,166,174,224,166,190,224,166,168,224,166,190,32,224,166,175,224,166,190,224,166,154,224,166,190,224,166,135,32,224,166,172,224,167,141,224,166,175,224,166,176,224,167,141,224,166,165,32,40,101,120,105,116,32,49,48,49,41,10,66,97,110,103,108,105,115,104,58,32,112,104,97,110,100,58,32,103,111,110,105,116,105,107,32,117,112,99,104,101,32,112,111,114,97,44,32,115,104,117,110,110,111,32,100,105,121,101,32,98,104,97,103,44,32,98,97,32,115,104,105,109,97,110,97,32,106,97,99,104,97,105,32,98,121,97,114,116,104,111,32,40,101,120,105,116,32,49,48,49,41,10\n.text\n"
s_colon: .asciz ":\n"
s_align: .asciz ".p2align 4\n"
s_nl: .asciz "\n"
s_nl_jo: .asciz "\n jo .Ltrap101\n"
s_fn: .asciz "fn_"
s_main: .asciz "main"
s_prolog: .asciz " push %rbp\n mov %rsp,%rbp\n push %rbx\n push %r12\n push %r13\n push %r14\n push %r15\n sub $4088,%rsp\n# frame pad pad pad pad pad pad pad pad\n"
s_rax_rdx_end: .asciz "(%rax),%rdx\n"
s_rax_r8_end: .asciz "(%rax),%r8\n"; s_mov_r8: .asciz " mov %r8,"
s_mov_r10_slot: .asciz " mov %r10,"
s_lea_slot_rax: .asciz " lea -"
s_cmpimm_rcx_disp: .asciz " cmpq $"
s_rcx_disp_nl: .asciz "(%rcx)\n"; s_comma_rcx_disp: .asciz ","
s_rcx_no_nl: .asciz "(%rcx)"
s_mov_rcx_slot: .asciz " mov %rcx,"
s_mov_slot_rcx: .asciz " mov -"
s_mov_rcx_rax: .asciz " mov %rcx,%rax\n"
s_mov_8rax_rdx: .asciz " mov 8(%rax),%rdx\n"
s_rbp_r10: .asciz "(%rbp),%r10\n"
s_restore_all: .asciz " mov -8(%rbp),%rbx\n mov -16(%rbp),%r12\n mov -24(%rbp),%r13\n mov -32(%rbp),%r14\n mov -40(%rbp),%r15\n leave\n ret\n"
s_ret: .asciz " mov -8(%rbp),%rbx\n mov -16(%rbp),%r12\n mov -24(%rbp),%r13\n mov -32(%rbp),%r14\n mov -40(%rbp),%r15\n leave\n ret\n"
s_mov: .asciz " mov "
s_minus: .asciz "-"
s_rbp: .asciz "(%rbp)"
s_comma: .asciz ","
s_comma_rax: .asciz ",%rax\n"
s_comma_rax_jo: .asciz ",%rax\n jo .Ltrap101\n"
s_movstore2: .asciz " mov %rax,"
s_comma_slot: .asciz ",-"
s_rbp_nl: .asciz "(%rbp)\n"
s_rbp_rax: .asciz "(%rbp),%rax\n"
s_movstore: .asciz " mov %rax,-"
s_movload: .asciz " mov -"
s_rbp_rcx: .asciz "(%rbp),%rcx\n"
s_movstore_rcx: .asciz " mov %rcx,-"
s_push: .asciz " push %rax\n"
s_push_rcx: .asciz " push %rcx\n"
s_push_rdx: .asciz " push %rdx\n"
s_pop_rdx: .asciz " pop %rdx\n"
s_pop_rax: .asciz " pop %rax\n"; s_pop_pre: .asciz " pop "
s_pop: .asciz " pop "
s_poprcx: .asciz " mov %rax,%rcx\n pop %rax\n"
s_add: .asciz " add %rcx,%rax\n jo .Ltrap101\n"
s_sub: .asciz " sub %rcx,%rax\n jo .Ltrap101\n"
s_imul: .asciz " imul %rcx,%rax\n jo .Ltrap101\n"
s_add_nojo: .asciz " add %rcx,%rax\n"
s_sub_nojo: .asciz " sub %rcx,%rax\n"
s_imul_nojo: .asciz " imul %rcx,%rax\n"
s_div: .asciz "test %rcx,%rcx;je .Ltrap101;cmp $-1,%rcx;jne 9f;movabs $-9223372036854775808,%rdx;cmp %rdx,%rax;je .Ltrap101;9:movslq %eax,%rdx;cmp %rdx,%rax;jne 2f;movslq %ecx,%rdx;cmp %rdx,%rcx;jne 2f;cltd;idiv %ecx;movslq %eax,%rax;jmp 3f;2:cqo;idiv %rcx;3:\n"
s_mod: .asciz "test %rcx,%rcx;je .Ltrap101;cmp $-1,%rcx;jne 9f;movabs $-9223372036854775808,%rdx;cmp %rdx,%rax;je .Ltrap101;9:movslq %eax,%rdx;cmp %rdx,%rax;jne 2f;movslq %ecx,%rdx;cmp %rdx,%rcx;jne 2f;cltd;idiv %ecx;movslq %edx,%rax;jmp 3f;2:cqo;idiv %rcx;mov %rdx,%rax;3:\n"
s_cmp: .asciz " mov %rax,%rcx\n pop %rax\n cmp %rcx,%rax\n"
s_fcmp: .asciz " mov %rax,%rcx\n pop %rax\n movq %rax,%xmm0\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n"
s_fadd: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n addsd %xmm1,%xmm0\n movq %xmm0,%rax\n"
s_fsub: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n subsd %xmm1,%xmm0\n movq %xmm0,%rax\n"
s_fmul: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n mulsd %xmm1,%xmm0\n movq %xmm0,%rax\n"
s_fdiv: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n divsd %xmm1,%xmm0\n movq %xmm0,%rax\n"
s_fneg: .asciz " movabs $-9223372036854775808,%rcx\n xor %rcx,%rax\n"
s_xmm: .asciz "%xmm"; s_movsd: .asciz " movsd "; s_movq: .asciz " movq "
s_addsd: .asciz " addsd "; s_subsd: .asciz " subsd "
s_mulsd: .asciz " mulsd "; s_divsd: .asciz " divsd "
s_ucomisd: .asciz " ucomisd "; s_xorpd: .asciz " xorpd "
s_cvtsi2sd: .asciz " cvtsi2sd %rax,"
s_sub_rsp: .asciz " sub $"; s_add_rsp: .asciz " add $"
s_ov_us: .asciz "__ov"
s_cs_mov_rsp_r10: .asciz " mov %rsp,%r10\n and $-16,%rsp\n"
s_cs_mov_r10_off: .asciz " mov %r10,"
s_cs_rsp_mem_nl: .asciz "(%rsp)\n"
s_cs_mov_off_rsp_rsp: .asciz "(%rsp),%rsp\n"
s_cs_comma_rsp_mem: .asciz ",(%rsp)\n"
s_cs_comma_rax_nl: .asciz ",%rax\n"
s_cs_mov_rax_comma: .asciz " mov %rax,"
s_rsp_nl2: .asciz ",%rsp\n"; s_rsp_mem_nl: .asciz "(%rsp)\n"
s_rax_comma: .asciz "%rax,"; s_rsp_mem_comma: .asciz "(%rsp),"
s_jp: .asciz " jp "; s_jnp: .asciz " jnp "
s_ja: .asciz " ja "; s_jbe: .asciz " jbe "
s_Lfskip: .asciz ".Lfskip"
s_lea8_rsp: .asciz " lea 8(%rsp),%rsp\n"
s_movq_rcx_pre: .asciz " movq %rcx,"
s_fsete: .asciz " sete %al\n setnp %dl\n and %dl,%al\n movzbq %al,%rax\n"
s_fsetne: .asciz " setne %al\n setp %dl\n or %dl,%al\n movzbq %al,%rax\n"
s_fsetb: .asciz " setb %al\n setnp %dl\n and %dl,%al\n movzbq %al,%rax\n"
s_fsetbe: .asciz " setbe %al\n setnp %dl\n and %dl,%al\n movzbq %al,%rax\n"
s_fseta: .asciz " seta %al\n movzbq %al,%rax\n"
s_fsetae: .asciz " setae %al\n movzbq %al,%rax\n"
s_setb: .asciz " setb %al\n"; s_setbe: .asciz " setbe %al\n"
s_seta: .asciz " seta %al\n"; s_setae: .asciz " setae %al\n"
s_ptr_sub: .asciz " sub %rax,%rcx\n jo .Ltrap101\n mov %rcx,%rax\n"
s_ptr_diff1: .asciz " sub %rax,%rcx\n jo .Ltrap101\n mov %rcx,%rax\n cqo\n mov $"
s_ptr_diff2: .asciz ",%rcx\n idiv %rcx\n"
s_sete: .asciz " sete %al\n"; s_setne: .asciz " setne %al\n"
s_setl: .asciz " setl %al\n"; s_setle: .asciz " setle %al\n"
s_setg: .asciz " setg %al\n"; s_setge: .asciz " setge %al\n"
s_movzb: .asciz " movzbq %al,%rax\n"
s_addpre: .asciz " add "; s_subpre: .asciz " sub "; s_imulpre: .asciz " imul "; s_cmppre: .asciz " cmp "
s_addimm: .asciz " add $"; s_subimm: .asciz " sub $"
s_addqimm: .asciz " addq $"; s_subqimm: .asciz " subq $"; s_imulimm: .asciz " imul $"; s_cmpimm: .asciz " cmpq $"
s_comma_rcx: .asciz ",%rcx\n"
s_movimm_rcx: .asciz " mov $"; s_immend_rcx: .asciz ",%rcx\n"
s_movabs_rcx: .asciz " movabs $"
s_mov_rax_rdx: .asciz " mov %rax,%rdx\n"
s_Lmod: .asciz ".Lmod"; s_Lmodend: .asciz ".Lmodend"
s_modfast1: .asciz " lea -1(%rcx),%rdx\n test %rdx,%rcx\n jne "
s_modfast2: .asciz "\n test %rax,%rax\n js "
s_modfast3: .asciz "\n and %rdx,%rax\n jmp "
s_colon_nl: .asciz ":\n"
s_shr_imm: .asciz " shr $"
s_sub_rax_rdx: .asciz " sub %rax,%rdx\n"
s_add_rcx: .asciz " add %rcx,%rax\n jo .Ltrap101\n"; s_sub_rcx: .asciz " sub %rcx,%rax\n jo .Ltrap101\n"
s_imul_rcx: .asciz " imul %rcx,%rax\n jo .Ltrap101\n"; s_cmp_rcx: .asciz " cmp %rcx,%rax\n"
s_add_rcx_nojo: .asciz " add %rcx,%rax\n"; s_sub_rcx_nojo: .asciz " sub %rcx,%rax\n"
s_imul_rcx_nojo: .asciz " imul %rcx,%rax\n"
s_rcx_only: .asciz "%rcx"; s_rax_only: .asciz "%rax"
s_lea_mul2: .asciz " lea (%rax,%rax),%rax\n"; s_lea_mul3: .asciz " lea (%rax,%rax,2),%rax\n"
s_lea_mul4: .asciz " lea (,%rax,4),%rax\n"; s_lea_mul5: .asciz " lea (%rax,%rax,4),%rax\n"
s_lea_mul8: .asciz " lea (,%rax,8),%rax\n"; s_lea_mul9: .asciz " lea (%rax,%rax,8),%rax\n"
s_mov_r15: .asciz " mov %rax,%r15\n"
s_add_r15: .asciz " add %r15,%rax\n jo .Ltrap101\n"
s_sub_r15: .asciz " sub %rax,%r15\n jo .Ltrap101\n mov %r15,%rax\n"
s_imul_r15: .asciz " imul %r15,%rax\n jo .Ltrap101\n"
s_add_r15_nojo: .asciz " add %r15,%rax\n"
s_sub_r15_nojo: .asciz " sub %rax,%r15\n mov %r15,%rax\n"
s_imul_r15_nojo: .asciz " imul %r15,%rax\n"
s_div_r15: .asciz " mov %rax,%rcx\n mov %r15,%rax\ntest %rcx,%rcx;je .Ltrap101;cmp $-1,%rcx;jne 9f;movabs $-9223372036854775808,%rdx;cmp %rdx,%rax;je .Ltrap101;9:movslq %eax,%rdx;cmp %rdx,%rax;jne 2f;movslq %ecx,%rdx;cmp %rdx,%rcx;jne 2f;cltd;idiv %ecx;movslq %eax,%rax;jmp 3f;2:cqo;idiv %rcx;3:\n"
s_mod_r15: .asciz " mov %rax,%rcx\n mov %r15,%rax\ntest %rcx,%rcx;je .Ltrap101;cmp $-1,%rcx;jne 9f;movabs $-9223372036854775808,%rdx;cmp %rdx,%rax;je .Ltrap101;9:movslq %eax,%rdx;cmp %rdx,%rax;jne 2f;movslq %ecx,%rdx;cmp %rdx,%rcx;jne 2f;cltd;idiv %ecx;movslq %edx,%rax;jmp 3f;2:cqo;idiv %rcx;mov %rdx,%rax;3:\n"
s_cmp_r15: .asciz " cmp %rax,%r15\n"
s_lea: .asciz " lea "; s_lparen: .asciz "("; s_rparen_rax: .asciz "),%rax\n"; s_rparen: .asciz "),"; s_rparen_only: .asciz ")"
s_add8_rsp: .asciz " add $8,%rsp\n"; s_add16_rsp: .asciz " add $16,%rsp\n"; s_sub8_rsp: .asciz " sub $8,%rsp\n"
s_pop_r15: .asciz " pop %r15\n"; s_popsp: .asciz " pop "; s_ret_only: .asciz " ret\n"
s_push_r10: .asciz " push %r10\n"; s_push_r11: .asciz " push %r11\n"
s_pop_r10: .asciz " pop %r10\n"; s_pop_r11: .asciz " pop %r11\n"
s_je: .asciz " je "; s_jne: .asciz " jne "; s_jl: .asciz " jl "
s_cmovb: .asciz " cmovb "; s_cmovbe: .asciz " cmovbe "
s_cmova: .asciz " cmova "; s_cmovae: .asciz " cmovae "
s_cmove: .asciz " cmove "; s_cmovne: .asciz " cmovne "; s_cmovl: .asciz " cmovl "
s_cmovle: .asciz " cmovle "; s_cmovg: .asciz " cmovg "; s_cmovge: .asciz " cmovge "
s_testjne: .asciz " test %rax,%rax\n jne "
s_test_rax: .asciz " test %rax,%rax\n"
s_logic_and: .asciz " and $1,%rax\n test %rax,%rax\n je "
s_logic_or: .asciz " and $1,%rax\n test %rax,%rax\n jne "
s_and1_nl: .asciz " and $1,%rax\n"
s_Llogic: .asciz ".Llogic"
s_Lstrneq: .asciz ".Lstrneq"; s_Lstrlp: .asciz ".Lstrlp"; s_Lstreq: .asciz ".Lstreq"; s_Lstrend: .asciz ".Lstrend"
s_strcmp1: .asciz " cmp %rdx,%rcx\n jne "
s_strcmp2: .asciz "\n xor %r8,%r8\n"
s_strcmp3: .asciz ":\n cmp %rdx,%r8\n jae "
s_strcmp4: .asciz "\n movzbq (%rsi,%r8),%r9\n movzbq (%rax,%r8),%r10\n cmp %r10,%r9\n jne "
s_strcmp5: .asciz "\n inc %r8\n jmp "
s_strcmp6: .asciz ":\n mov $1,%rax\n jmp "
s_strcmp7: .asciz ":\n xor %eax,%eax\n"
s_colon_nl2: .asciz ":\n"
s_xor1: .asciz " xor $1,%rax\n"
s_jle: .asciz " jle "; s_jg: .asciz " jg "; s_jge: .asciz " jge "
s_neg: .asciz " neg %rax\n jo .Ltrap101\n"
s_neg_nojo: .asciz " neg %rax\n"
s_not: .asciz " test %rax,%rax\n sete %al\n movzbq %al,%rax\n"
s_one: .asciz " mov $1,%rax\n"; s_zero: .asciz " xor %eax,%eax\n"
s_movimm: .asciz " mov $"
s_immend: .asciz ",%rax\n"
s_call: .asciz " call "
s_testje: .asciz " test %rax,%rax\n je "
s_jmp: .asciz " jmp "
s_Lelse: .asciz ".Lelse"; s_Lend: .asciz ".Lend"; s_Lloop: .asciz ".Lloop"; s_Lret: .asciz ".Lret"; s_Liret: .asciz ".Liret"; s_Lcont: .asciz ".Lcont"
s_prolog_head: .asciz " push %rbp\n mov %rsp,%rbp\n"
s_pushsp: .asciz " push "
s_push_r15: .asciz " push %r15\n"
s_subframe: .asciz " sub $"
s_rsp_nl: .asciz ",%rsp\n"
s_hash: .asciz "#"; s_space: .asciz " "
s_xor_eax: .asciz " xor %eax,%eax\n"
s_mainconv: .asciz " test %rdx,%rdx\n je 9f\n mov $101,%rax\n9:\n"
s_movq0: .asciz " movq $0,"
s_mov_minus: .asciz " mov -"
s_rbp_comma: .asciz "(%rbp),"
s_rbp_r15: .asciz "(%rbp),%r15\n"
s_leave_ret: .asciz " leave\n ret\n"
r_rdi: .asciz "%rdi"; r_rsi: .asciz "%rsi"; r_rdx: .asciz "%rdx"
r_rcx: .asciz "%rcx"; r_r8: .asciz "%r8"; r_r9: .asciz "%r9"
argregs: .quad r_rdi,r_rsi,r_rdx,r_rcx,r_r8,r_r9
v_rbx: .asciz "%rbx"; v_r12: .asciz "%r12"; v_r13: .asciz "%r13"; v_r14: .asciz "%r14"
v_r10: .asciz "%r10"; v_r11: .asciz "%r11"
varregs: .quad v_rbx,v_r12,v_r13,v_r14,v_r10,v_r11
varbregs: .quad vb_rbx,vb_r12,vb_r13,vb_r14,vb_r10,vb_r11
vb_rbx: .asciz "%bl"; vb_r12: .asciz "%r12b"; vb_r13: .asciz "%r13b"
vb_r14: .asciz "%r14b"; vb_r10: .asciz "%r10b"; vb_r11: .asciz "%r11b"
s_movb_imm: .asciz " movb $"; s_movzbq_sp: .asciz " movzbq "
s_comma_rax_nl: .asciz ",%rax\n"; s_lparen_c: .asciz "("
s_comma8_rp: .asciz ",8)"; s_rp_c: .asciz ")"
s_mov_rax_rax: .asciz " mov %rax,%rax\n" 
lang_lo_tab: .quad -128,-32768,-2147483648,0,0,0,0,0,-9223372036854775808,0
lang_hi_tab: .quad 127,32767,2147483647,255,65535,4294967295,0,0,9223372036854775807,1114111
s46s_movabs_rcx: .asciz " movabs $"
s46s_range_cmp: .asciz ",%rcx\n cmp %rcx,%rax\n ja .Ltrap101\n"
s46s_char_surr: .asciz " mov %rax,%rcx\n sub $55296,%rcx\n cmp $2047,%rcx\n jbe .Ltrap101\n"
s46s_tr38: .asciz " movsbq %al,%rax\n"
s46s_tr39: .asciz " movswq %ax,%rax\n"
s46s_tr40: .asciz " movslq %eax,%rax\n"
s46s_tr41: .asciz " movzbq %al,%rax\n"
s46s_tr42: .asciz " movzwq %ax,%rax\n"
s46s_tr43: .asciz " mov %eax,%eax\n"
s46s_tr48: .asciz " movq %rax,%xmm0\n cvtsd2ss %xmm0,%xmm0\n movd %xmm0,%eax\n"
s46s_add: .asciz " add %rcx,%rax\n"
s_bit_and: .asciz " and %rcx,%rax\n"
s_bit_or: .asciz " or %rcx,%rax\n"
s_bit_xor: .asciz " xor %rcx,%rax\n"
s_bit_shl: .asciz " shl %cl,%rax\n"
s_bit_sar: .asciz " sar %cl,%rax\n"
s_bit_shr: .asciz " shr %cl,%rax\n"
s_bit_cmpw: .asciz " cmp $"
s_bit_cmpw2: .asciz ",%rcx\n jae .Ltrap101\n"
s46s_sub: .asciz " sub %rcx,%rax\n"
s46s_imul: .asciz " imul %rcx,%rax\n jo .Ltrap101\n"
s46s_umul: .asciz " mul %rcx\n test %rdx,%rdx\n jne .Ltrap101\n"
s46s_jc: .asciz " jc .Ltrap101\n"
s46s_jo: .asciz " jo .Ltrap101\n"
s46s_test_rcx: .asciz " test %rcx,%rcx\n je .Ltrap101\n"
s46s_sdiv_pre: .asciz " cmp $-1,%rcx\n jne 8f\n movabs $-9223372036854775808,%r8\n cmp %r8,%rax\n je .Ltrap101\n8: cqo\n"
s46s_idiv: .asciz " idiv %rcx\n"
s46s_idiv_mod: .asciz " idiv %rcx\n mov %rdx,%rax\n"
s46s_udiv_pre: .asciz " xor %edx,%edx\n"
s46s_udiv: .asciz " div %rcx\n"
s46s_udiv_mod: .asciz " div %rcx\n mov %rdx,%rax\n"
s46s_f32_pre: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n"
s46s_addss: .asciz " addss %xmm1,%xmm0\n"
s46s_subss: .asciz " subss %xmm1,%xmm0\n"
s46s_mulss: .asciz " mulss %xmm1,%xmm0\n"
s46s_divss: .asciz " divss %xmm1,%xmm0\n"
s46s_f32_post: .asciz " movd %xmm0,%eax\n"
s46s_cmp: .asciz " cmp %rcx,%rax\n"
s46s_sete: .asciz " sete %al\n"
s46s_setne: .asciz " setne %al\n"
s46s_setl: .asciz " setl %al\n"
s46s_setle: .asciz " setle %al\n"
s46s_setg: .asciz " setg %al\n"
s46s_setge: .asciz " setge %al\n"
s46s_setb: .asciz " setb %al\n"
s46s_setbe: .asciz " setbe %al\n"
s46s_seta: .asciz " seta %al\n"
s46s_setae: .asciz " setae %al\n"
s46s_movzb: .asciz " movzbq %al,%rax\n"
s46s_f32_cmp_pre: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n ucomiss %xmm1,%xmm0\n"
s46s_f32_eq: .asciz " sete %al\n setnp %cl\n and %cl,%al\n"
s46s_f32_ne: .asciz " setne %al\n setp %cl\n or %cl,%al\n"
s46s_f32_lt: .asciz " setb %al\n setnp %cl\n and %cl,%al\n"
s46s_f32_le: .asciz " setbe %al\n setnp %cl\n and %cl,%al\n"
s46s_push_rax: .asciz " push %rax\n"
s46s_pop_rax: .asciz " pop %rax\n"
s46s_lea_slot_pre: .asciz " lea "
s46s_comma_rdx: .asciz ",%rdx\n"
s46s_movdqu_rax: .asciz " movdqu (%rax),%xmm0\n"
s46s_movdqu_rax16: .asciz " movdqu 16(%rax),%xmm0\n"
s46s_movdqu_rcx1: .asciz " movdqu (%rcx),%xmm1\n"
s46s_movdqu_rcx1_16: .asciz " movdqu 16(%rcx),%xmm1\n"
s46s_movdqu_store: .asciz " movdqu %xmm0,(%rdx)\n"
s46s_movdqu_store16: .asciz " movdqu %xmm0,16(%rdx)\n"
s46s_addpd: .asciz " addpd %xmm1,%xmm0\n"
s46s_subpd: .asciz " subpd %xmm1,%xmm0\n"
s46s_mulpd: .asciz " mulpd %xmm1,%xmm0\n"
s46s_divpd: .asciz " divpd %xmm1,%xmm0\n"
s46s_paddq: .asciz " paddq %xmm1,%xmm0\n"
s46s_psubq: .asciz " psubq %xmm1,%xmm0\n"
s46s_mov_off_rax_r8: .asciz " mov "
s46s_rax_r8_end: .asciz "(%rax),%r8\n"
s46s_imul_off_rcx_r8: .asciz " imul "
s46s_rcx_r8_jo: .asciz "(%rcx),%r8\n jo .Ltrap101\n"
s46s_mov_r8_off_rdx: .asciz " mov %r8,"
s46s_rdx_end: .asciz "(%rdx)\n"
s46s_f32_neg: .asciz " mov $-2147483648,%ecx\n xor %ecx,%eax\n"
s46s_widen32: .asciz " movq %rax,%xmm0\n cvtss2sd %xmm0,%xmm0\n movq %xmm0,%rax\n"
s46s_cvtsi2ss: .asciz " cvtsi2ss %rax,%xmm0\n movd %xmm0,%eax\n"
s46s_u64_f64: .asciz " mov %rax,%rcx\n shr $1,%rax\n and $1,%ecx\n or %rcx,%rax\n cvtsi2sd %rax,%xmm0\n addsd %xmm0,%xmm0\n movq %xmm0,%rax\n"
s46s_f64_u64: .asciz " movq %rax,%xmm0\n ucomisd %xmm0,%xmm0\n jp 9f\n movabs $4895412794951729152,%rcx\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n jae 7f\n movabs $4890909195324358656,%rcx\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n jae 8f\n xor %ecx,%ecx\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n jbe 9f\n cvttsd2si %xmm0,%rax\n jmp 6f\n8: subsd %xmm1,%xmm0\n cvttsd2si %xmm0,%rax\n movabs $-9223372036854775808,%rcx\n xor %rcx,%rax\n jmp 6f\n7: mov $-1,%rax\n jmp 6f\n9: xor %eax,%eax\n6:\n"
s46s_mov_8rax_rax: .asciz " mov 8(%rax),%rax\n"
s46s_mov_rax_rcx: .asciz " mov %rax,%rcx\n"
s46s_pop_rcx: .asciz " pop %rcx\n"
s46s_cmp_rcx_rax: .asciz " cmp %rcx,%rax\n jae .Ltrap101\n"
s46s_char_of: .asciz "char_of("
s46s_rparen: .asciz ")"
s46s_vec0: .asciz "Vec"
s46s_vec1: .asciz "vektor"
s46s_vec2: .asciz "ভেক্টর"
s46s_str0: .asciz "String"
s46s_str1: .asciz "nijlekha"
s46s_str2: .asciz "নিজলেখা"
s46s_string_slice_emit: .asciz " mov 8(%rax),%rdx\n mov (%rax),%rax\n"
s_tk10_str_from_bytes_emit: .asciz " mov %rax,%rdx\n pop %rax\n"
s_tk4_finished_emit: .asciz " xor %eax,%eax\n test %rdx,%rdx\n je .Ltki90\n cmpq $0,24(%rdx)\n je .Ltki90\n mov $1,%rax\n.Ltki90:\n"
s_tk4_cancelled_emit: .asciz " xor %eax,%eax\n test %rdx,%rdx\n je .Ltki91\n cmpq $2,24(%rdx)\n jne .Ltki91\n mov $1,%rax\n.Ltki91:\n"
s46s_char_from: .asciz " mov %rax,%rdx\n cmp $1114111,%rax\n ja 8f\n mov %rax,%rcx\n sub $55296,%rcx\n cmp $2047,%rcx\n jbe 8f\n xor %edx,%edx\n jmp "
s46s_char_from2: .asciz "8: xor %eax,%eax\n mov $1,%rdx\n"
s46s_vec_slice_emit: .asciz " mov (%rax),%rcx\n mov %rcx,"
s46s_vec_slice_emit2: .asciz " mov 8(%rax),%rcx\n mov %rcx,"
s46s_comma_rcx: .asciz ",%rcx\n"
s46s_slice_idx: .asciz " pop %rax\n cmp %rdx,%rax\n jae 8f\n mov (%rcx,%rax,8),%rax\n jmp 9f\n8: mov $101,%rdi\n mov $231,%rax\n syscall\n9:\n"
s46s_slice_idx_expr: .asciz " mov %rax,%rdx\n pop %rcx\n cmp 8(%rcx),%rdx\n jae 8f\n mov (%rcx),%rcx\n mov (%rcx,%rdx,8),%rax\n jmp 9f\n8: mov $101,%rdi\n mov $231,%rax\n syscall\n9:\n"
s46s_comma_rax: .asciz ",%rax\n"
s46s_off_rax_rcx: .asciz "(%rax),%rcx\n"
s46s_rcx_comma: .asciz "%rcx,"
s46s_slice_len: .asciz " mov 8(%rax),%rax\n"
s46s_rbp_rcx: .asciz "(%rbp),%rcx\n"
s46s_mov_rsp_rax: .asciz " mov (%rsp),%rax\n"
s46s_rax_comma: .asciz "%rax,"
s46s_rdx_nl: .asciz "%rdx\n"
s46s_comma_r8: .asciz ",%r8\n"
s46s_slice_store: .asciz " pop %rax\n cmp %r8,%rax\n jae 8f\n mov %rdx,(%rcx,%rax,8)\n jmp 9f\n8: mov $101,%rdi\n mov $231,%rax\n syscall\n9:\n"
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
kw11_0: .byte 105,54,52
kw11_1: .byte 115,111,110,103,107,104,121,97
kw11_2: .byte 224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190
kw12_0: .byte 98,111,111,108
kw12_1: .byte 98,117,108
kw12_2: .byte 224,166,172,224,167,129,224,166,178
kw13_0: .byte 115,116,114,117,99,116
kw13_1: .byte 107,97,116,104,97,109,111
kw13_2: .byte 224,166,149,224,166,190,224,166,160,224,166,190,224,166,174,224,167,139
kw14_0: .byte 101,110,117,109
kw14_1: .byte 116,97,108,105,107,97
kw14_2: .byte 224,166,164,224,166,190,224,166,178,224,166,191,224,166,149,224,166,190
kw15_0: .byte 109,97,116,99,104
kw15_1: .byte 109,105,108,97,111
kw15_2: .byte 224,166,174,224,167,135,224,166,178,224,166,190,224,166,147
kw16_0: .byte 115,116,114
kw16_1: .byte 108,101,107,104,97
kw16_2: .byte 224,166,178,224,167,135,224,166,150,224,166,190
kw17_0: .byte 79,112,116,105,111,110
kw17_1: .byte 98,105,107,111,108,112,111
kw17_2: .byte 224,166,172,224,166,191,224,166,149,224,166,178,224,167,141,224,166,170
kw18_0: .byte 83,111,109,101
kw18_1: .byte 107,105,99,104,117
kw18_2: .byte 224,166,149,224,166,191,224,166,155,224,167,129
kw19_0: .byte 78,111,110,101
kw19_1: .byte 110,101,105
kw19_2: .byte 224,166,168,224,167,135,224,166,135
kw20_0: .byte 82,101,115,117,108,116
kw20_1: .byte 102,111,108,97,102,111,108
kw20_2: .byte 224,166,171,224,166,178,224,166,190,224,166,171,224,166,178
kw21_0: .byte 79,107
kw21_1: .byte 116,104,105,107
kw21_2: .byte 224,166,160,224,166,191,224,166,149
kw22_0: .byte 69,114,114
kw22_1: .byte 98,104,117,108
kw22_2: .byte 224,166,173,224,167,129,224,166,178
kw23_0: .byte 108,101,110
kw23_1: .byte 100,111,105,114,103,104,111
kw23_2: .byte 224,166,166,224,167,136,224,166,176,224,167,141,224,166,152,224,167,141,224,166,175
kw24_0: .byte 115,121,115,99,97,108,108
kw24_1: .byte 115,121,115,116,101,109,99,97,108,108
kw24_2: .byte 224,166,184,224,166,191,224,166,184,224,167,141,224,166,159,224,167,135,224,166,174,224,166,149,224,166,178
kw25_0: .byte 108,111,97,100,56
kw25_1: .byte 112,111,114,111,56
kw25_2: .byte 224,166,170,224,166,161,224,166,188,224,167,139,224,167,174
kw26_0: .byte 115,116,111,114,101,56
kw26_1: .byte 108,101,107,104,111,56
kw26_2: .byte 224,166,178,224,167,135,224,166,150,224,167,139,224,167,174
kw27_0: .byte 108,111,97,100,54,52
kw27_1: .byte 112,111,114,111,54,52
kw27_2: .byte 224,166,170,224,166,161,224,166,188,224,167,139,224,167,172,224,167,170
kw28_0: .byte 115,116,111,114,101,54,52
kw28_1: .byte 108,101,107,104,111,54,52
kw28_2: .byte 224,166,178,224,167,135,224,166,150,224,167,139,224,167,172,224,167,170
kw29_0: .byte 97,114,103
kw29_1: .byte 106,117,107,116,105
kw29_2: .byte 224,166,175,224,167,129,224,166,149,224,167,141,224,166,164,224,166,191
kw30_0: .byte 97,114,103,99
kw30_1: .byte 106,117,107,116,105,95,103,111,110,97
kw30_2: .byte 224,166,175,224,167,129,224,166,149,224,167,141,224,166,164,224,166,191,224,166,151,224,166,163,224,166,168,224,166,190
kw31_0: .byte 115,116,114,95,112,116,114
kw31_1: .byte 108,101,107,104,97,95,116,104,105,107,97,110,97
kw31_2: .byte 224,166,178,224,167,135,224,166,150,224,166,190,224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190
kw32_0: .byte 100,101,99,108
kw32_1: .byte 103,104,111,115,104,111,110,97
kw32_2: .byte 224,166,152,224,167,139,224,166,183,224,166,163,224,166,190
kw33_0: .byte 117,110,115,97,102,101
kw33_1: .byte 111,110,105,114,97,112,111,100
kw33_2: .byte 224,166,133,224,166,168,224,166,191,224,166,176,224,166,190,224,166,170,224,166,166
kw34_0: .byte 100,101,102,101,114
kw34_1: .byte 115,104,101,115,104,101,95,107,111,114,111
kw34_2: .byte 224,166,182,224,167,135,224,166,183,224,167,135,95,224,166,149,224,166,176,224,167,139
kw35_0: .byte 109,111,100
kw35_1: .byte 109,111,100,117,108,101
kw35_2: .byte 224,166,174,224,166,161,224,166,191,224,166,137,224,166,178
kw36_0: .byte 117,115,101
kw36_1: .byte 98,121,97,98,111,104,97,114
kw36_2: .byte 224,166,172,224,167,141,224,166,175,224,166,172,224,166,185,224,166,190,224,166,176
kw37_0: .byte 105,110,108,105,110,101
kw37_1: .byte 115,104,111,114,97,115,104,111,114,105
kw37_2: .byte 224,166,184,224,166,176,224,166,190,224,166,184,224,166,176,224,166,191
kw38_0: .byte 109,101,109,99,112,121
kw38_1: .byte 109,101,109,107,111,112,105
kw38_2: .byte 224,166,174,224,167,135,224,166,174,224,166,149,224,166,170,224,166,191
kw39_0: .byte 116,114,97,112
kw39_1: .byte 112,104,97,110,100
kw39_2: .byte 224,166,171,224,166,190,224,166,129,224,166,166
kw40_0: .byte 116,114,97,105,116
kw40_1: .byte 103,117,110
kw40_2: .byte 224,166,151,224,167,129,224,166,163
kw41_0: .byte 105,109,112,108
kw41_1: .byte 98,97,115,116,111,98,97,121,111,110
kw41_2: .byte 224,166,172,224,166,190,224,166,184,224,167,141,224,166,164,224,166,172,224,166,190,224,166,175,224,166,188,224,166,168
kw42_0: .byte 102,111,114
kw42_1: .byte 106,111,110,110,111
kw42_2: .byte 224,166,156,224,166,168,224,167,141,224,166,175
kw43_0: .byte 83,101,108,102
kw43_1: .byte 110,105,106,101
kw43_2: .byte 224,166,168,224,166,191,224,166,156,224,167,135
kw44_0: .byte 115,101,108,102
kw44_1: .byte 97,109,105
kw44_2: .byte 224,166,134,224,166,174,224,166,191
kw45_0: .byte 115,121,115,99,97,108,108,54
kw45_1: .byte 115,121,115,116,101,109,99,97,108,108,54
kw45_2: .byte 224,166,184,224,166,191,224,166,184,224,167,141,224,166,159,224,167,135,224,166,174,224,166,149,224,166,178,224,167,172
kw46_0: .byte 97,116,111,109,105,99,95,108,111,97,100
kw46_1: .byte 112,97,114,111,109,97,110,117,95,112,111,114,111
kw46_2: .byte 224,166,170,224,166,176,224,166,174,224,166,190,224,166,163,224,167,129,95,224,166,170,224,166,161,224,166,188,224,167,139
kw47_0: .byte 97,116,111,109,105,99,95,115,116,111,114,101
kw47_1: .byte 112,97,114,111,109,97,110,117,95,108,101,107,104,111
kw47_2: .byte 224,166,170,224,166,176,224,166,174,224,166,190,224,166,163,224,167,129,95,224,166,178,224,167,135,224,166,150,224,167,139
kw48_0: .byte 97,116,111,109,105,99,95,97,100,100
kw48_1: .byte 112,97,114,111,109,97,110,117,95,106,111,103
kw48_2: .byte 224,166,170,224,166,176,224,166,174,224,166,190,224,166,163,224,167,129,95,224,166,175,224,167,139,224,166,151
kw49_0: .byte 97,116,111,109,105,99,95,99,97,115
kw49_1: .byte 112,97,114,111,109,97,110,117,95,98,111,100,111,108
kw49_2: .byte 224,166,170,224,166,176,224,166,174,224,166,190,224,166,163,224,167,129,95,224,166,172,224,166,166,224,166,178
kw50_0: .byte 97,116,111,109,105,99,95,115,119,97,112
kw50_1: .byte 112,97,114,111,109,97,110,117,95,98,111,100,108,97,98,111,100,108,105
kw50_2: .byte 224,166,170,224,166,176,224,166,174,224,166,190,224,166,163,224,167,129,95,224,166,133,224,166,166,224,166,178,224,166,172,224,166,166,224,166,178
kw51_0: .byte 102,110,95,97,100,100,114
kw51_1: .byte 107,97,106,95,116,104,105,107,97,110,97
kw51_2: .byte 224,166,149,224,166,190,224,166,156,224,167,135,224,166,176,95,224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190
kw52_0: .byte 99,97,108,108,95,112,116,114
kw52_1: .byte 116,104,105,107,97,110,97,95,100,97,107,111
kw52_2: .byte 224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190,95,224,166,161,224,166,190,224,166,149,224,167,139
kw53_0: .byte 99,112,117,95,112,97,117,115,101
kw53_1: .byte 99,112,117,95,98,105,115,104,114,97,109
kw53_2: .byte 224,166,184,224,166,191,224,166,170,224,166,191,224,166,135,224,166,137,95,224,166,172,224,166,191,224,166,182,224,167,141,224,166,176,224,166,190,224,166,174
kw54_0: .byte 102,101,110,99,101
kw54_1: .byte 98,101,114,97
kw54_2: .byte 224,166,172,224,167,135,224,166,161,224,166,188,224,166,190
kw55_0: .byte 114,117,110,116,105,109,101,95,99,101,108,108
kw55_1: .byte 114,117,110,116,105,109,101,95,103,104,111,114
kw55_2: .byte 224,166,176,224,166,190,224,166,168,224,166,159,224,166,190,224,166,135,224,166,174,95,224,166,152,224,166,176
kw56_0: .byte 99,108,111,110,101,95,116,104,114,101,97,100
kw56_1: .byte 115,117,116,97,95,110,111,107,111,108
kw56_2: .byte 224,166,184,224,167,129,224,166,164,224,166,190,95,224,166,168,224,166,149,224,166,178
kw57_0: .byte 116,104,114,101,97,100,95,115,112,97,119,110
kw57_1: .byte 115,117,116,97,95,99,104,97,108,117
kw57_2: .byte 224,166,184,224,167,129,224,166,164,224,166,190,95,224,166,154,224,166,190,224,166,178,224,167,129
kw58_0: .byte 100,121,110
kw58_1: .byte 99,104,111,108,111,109,97,110
kw58_2: .byte 224,166,154,224,166,178,224,166,174,224,166,190,224,166,168
kw59_0: .byte 116,121,112,101,95,119,111,114,100,115
kw59_1: .byte 112,114,111,107,97,114,95,115,104,111,98,100,111
kw59_2: .byte 224,166,170,224,167,141,224,166,176,224,166,149,224,166,190,224,166,176,95,224,166,182,224,166,172,224,167,141,224,166,166
kw60_0: .byte 114,101,102,95,97,100,100,114
kw60_1: .byte 100,104,97,114,95,116,104,105,107,97,110,97
kw60_2: .byte 224,166,167,224,166,190,224,166,176,224,167,135,224,166,176,95,224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190
kw61_0: .byte 99,97,115,116
kw61_1: .byte 114,117,112,97,110,116,111,114
kw61_2: .byte 224,166,176,224,167,130,224,166,170,224,166,190,224,166,168,224,167,141,224,166,164,224,166,176
kw62_0: .byte 97,115,121,110,99
kw62_1: .byte 101,107,115,104,97,116,104,101
kw62_2: .byte 224,166,143,224,166,149,224,166,184,224,166,190,224,166,165,224,167,135
kw63_0: .byte 97,119,97,105,116
kw63_1: .byte 111,112,101,107,107,104,97
kw63_2: .byte 224,166,133,224,166,170,224,167,135,224,166,149,224,167,141,224,166,183,224,166,190
kw64_0: .byte 70,117,116,117,114,101
kw64_1: .byte 66,104,97,98,105,115,104,121,97,116
kw64_2: .byte 224,166,173,224,166,172,224,166,191,224,166,183,224,167,141,224,166,175,224,167,142
kw65_0: .byte 84,97,115,107
kw65_1: .byte 75,97,106,68,111,108
kw65_2: .byte 224,166,149,224,166,190,224,166,156,224,166,166,224,166,178
kw66_0: .byte 98,108,111,99,107,95,111,110
kw66_1: .byte 99,104,97,108,105,121,101,95,100,97,111
kw66_2: .byte 224,166,154,224,166,190,224,166,178,224,166,191,224,166,175,224,166,188,224,167,135,95,224,166,166,224,166,190,224,166,147
kw67_0: .byte 115,112,97,119,110,95,116,97,115,107
kw67_1: .byte 100,111,108,95,99,104,97,108,117
kw67_2: .byte 224,166,166,224,166,178,95,224,166,154,224,166,190,224,166,178,224,167,129
kw68_0: .byte 114,101,97,100,121,95,116,97,115,107
kw68_1: .byte 112,114,111,115,116,117,116
kw68_2: .byte 224,166,170,224,167,141,224,166,176,224,166,184,224,167,141,224,166,164,224,167,129,224,166,164
kw69_0: .byte 115,108,101,101,112,95,116,97,115,107
kw69_1: .byte 103,104,117,109,111
kw69_2: .byte 224,166,152,224,167,129,224,166,174,224,167,139
kw70_0: .byte 121,105,101,108,100,95,116,97,115,107
kw70_1: .byte 99,104,104,97,114,111
kw70_2: .byte 224,166,155,224,166,190,224,166,161,224,166,188,224,167,139
kw71_0: .byte 98,114,101,97,107
kw71_1: .byte 116,104,97,109,111
kw71_2: .byte 224,166,165,224,166,190,224,166,174,224,167,139
kw72_0: .byte 99,111,110,116,105,110,117,101
kw72_1: .byte 99,104,111,108,117,107
kw72_2: .byte 224,166,154,224,166,178,224,167,129,224,166,149
kw73_0: .byte 112,114,105,118
kw73_1: .byte 103,111,112,111,110
kw73_2: .byte 224,166,151,224,167,139,224,166,170,224,166,168
kw74_0: .byte 102,111,114,103,101,116
kw74_1: .byte 98,104,117,108,101,95,106,97,111
kw74_2: .byte 224,166,173,224,167,129,224,166,178,224,167,135,95,224,166,175,224,166,190,224,166,147
kw75_0: .byte 102,54,52
kw75_1: .byte 100,111,115,104,111,109,105,107,54,52
kw75_2: .byte 224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,172,224,167,170
kw76_0: .byte 102,54,52,95,98,105,116,115
kw76_1: .byte 100,111,115,104,111,109,105,107,54,52,95,98,105,116
kw76_2: .byte 224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,172,224,167,170,95,224,166,172,224,166,191,224,166,159
kw77_0: .byte 98,105,116,115,95,102,54,52
kw77_1: .byte 98,105,116,95,100,111,115,104,111,109,105,107,54,52
kw77_2: .byte 224,166,172,224,166,191,224,166,159,95,224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,172,224,167,170
kw78_0: .byte 116,121,112,101
kw78_1: .byte 112,114,111,107,97,114
kw78_2: .byte 224,166,170,224,167,141,224,166,176,224,166,149,224,166,190,224,166,176
kw79_0: .byte 99,111,110,115,116
kw79_1: .byte 115,116,104,105,114
kw79_2: .byte 224,166,184,224,167,141,224,166,165,224,166,191,224,166,176
kw80_0: .byte 105,56
kw80_1: .byte 115,111,110,103,107,104,121,97,56
kw80_2: .byte 224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,174
kw81_0: .byte 105,49,54
kw81_1: .byte 115,111,110,103,107,104,121,97,49,54
kw81_2: .byte 224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,167,224,167,172
kw82_0: .byte 105,51,50
kw82_1: .byte 115,111,110,103,107,104,121,97,51,50
kw82_2: .byte 224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,169,224,167,168
kw83_0: .byte 117,56
kw83_1: .byte 111,115,111,110,103,107,104,121,97,56
kw83_2: .byte 224,166,133,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,174
kw84_0: .byte 117,49,54
kw84_1: .byte 111,115,111,110,103,107,104,121,97,49,54
kw84_2: .byte 224,166,133,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,167,224,167,172
kw85_0: .byte 117,51,50
kw85_1: .byte 111,115,111,110,103,107,104,121,97,51,50
kw85_2: .byte 224,166,133,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,169,224,167,168
kw86_0: .byte 117,54,52
kw86_1: .byte 111,115,111,110,103,107,104,121,97,54,52
kw86_2: .byte 224,166,133,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,172,224,167,170
kw87_0: .byte 117,115,105,122,101
kw87_1: .byte 97,107,97,114,115,111,110,103,107,104,121,97
kw87_2: .byte 224,166,134,224,166,149,224,166,190,224,166,176,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190
kw88_0: .byte 105,115,105,122,101
kw88_1: .byte 99,104,105,110,104,111,97,107,97,114,115,111,110,103,107,104,121,97
kw88_2: .byte 224,166,154,224,166,191,224,166,185,224,167,141,224,166,168,224,166,134,224,166,149,224,166,190,224,166,176,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190
kw89_0: .byte 99,104,97,114
kw89_1: .byte 97,107,107,104,111,114
kw89_2: .byte 224,166,133,224,166,149,224,167,141,224,166,183,224,166,176
kw90_0: .byte 102,51,50
kw90_1: .byte 100,111,115,104,111,109,105,107,51,50
kw90_2: .byte 224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,169,224,167,168
kw91_0: .byte 105,54,52,120,52
kw91_1: .byte 115,111,110,103,107,104,121,97,54,52,120,52
kw91_2: .byte 224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,172,224,167,170,120,224,167,170
kw92_0: .byte 102,54,52,120,50
kw92_1: .byte 100,111,115,104,111,109,105,107,54,52,120,50
kw92_2: .byte 224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,172,224,167,170,120,224,167,168
kw93_0: .byte 99,104,97,114,95,99,111,100,101
kw93_1: .byte 97,107,107,104,111,114,95,99,111,100,101
kw93_2: .byte 224,166,133,224,166,149,224,167,141,224,166,183,224,166,176,95,224,166,149,224,167,139,224,166,161
kw94_0: .byte 99,104,97,114,95,111,102
kw94_1: .byte 97,107,107,104,111,114,95,104,111,116,101
kw94_2: .byte 224,166,133,224,166,149,224,167,141,224,166,183,224,166,176,95,224,166,185,224,166,164,224,167,135
kw95_0: .byte 99,104,97,114,95,102,114,111,109,95,99,111,100,101
kw95_1: .byte 97,107,107,104,111,114,95,99,111,100,101,95,104,111,116,101
kw95_2: .byte 224,166,133,224,166,149,224,167,141,224,166,183,224,166,176,95,224,166,149,224,167,139,224,166,161,95,224,166,185,224,166,164,224,167,135
kw96_0: .byte 118,101,99,95,115,108,105,99,101
kw96_1: .byte 118,101,99,95,116,117,107,114,111
kw96_2: .byte 224,166,173,224,167,135,224,166,149,224,167,141,224,166,159,224,166,176,95,224,166,159,224,167,129,224,166,149,224,166,176,224,167,139
kw97_0: .byte 118,101,99,95,115,108,105,99,101,95,109,117,116
kw97_1: .byte 118,101,99,95,116,117,107,114,111,95,98,111,100,108,97,110,111
kw97_2: .byte 224,166,173,224,167,135,224,166,149,224,167,141,224,166,159,224,166,176,95,224,166,159,224,167,129,224,166,149,224,166,176,224,167,139,95,224,166,172,224,166,166,224,166,178,224,166,190,224,166,168,224,167,139
kw98_0: .byte 102,51,50,95,98,105,116,115
kw98_1: .byte 100,111,115,104,111,109,105,107,51,50,95,98,105,116
kw98_2: .byte 224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,169,224,167,168,95,224,166,172,224,166,191,224,166,159
kw99_0: .byte 98,105,116,115,95,102,51,50
kw99_1: .byte 98,105,116,95,100,111,115,104,111,109,105,107,51,50
kw99_2: .byte 224,166,172,224,166,191,224,166,159,95,224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,169,224,167,168
kw100_0: .byte 112,97,110,105,99
kw100_1: .byte 112,97,110,105,107
kw100_2: .byte 224,166,170,224,167,141,224,166,175,224,166,190,224,166,168,224,166,191,224,166,149
kw101_0: .byte 99,97,116,99,104,95,117,110,119,105,110,100
kw101_1: .byte 112,97,110,105,107,95,100,104,111,114,111
kw101_2: .byte 224,166,170,224,167,141,224,166,175,224,166,190,224,166,168,224,166,191,224,166,149,95,224,166,167,224,166,176,224,167,139
kw102_0: .byte 99,97,110,99,101,108,95,116,97,115,107
kw102_1: .byte 107,97,106,95,98,97,116,105,108
kw102_2: .byte 224,166,149,224,166,190,224,166,156,95,224,166,172,224,166,190,224,166,164,224,166,191,224,166,178
kw103_0: .byte 115,101,108,101,99,116,50
kw103_1: .byte 98,97,99,104,97,105,50
kw103_2: .byte 224,166,172,224,166,190,224,166,155,224,166,190,224,166,135,224,167,168
kw104_0: .byte 101,120,116,101,114,110
kw104_1: .byte 98,97,104,105,114
kw104_2: .byte 224,166,172,224,166,190,224,166,185,224,166,191,224,166,176
kw105_0: .byte 109,111,118,101
kw105_1: .byte 115,111,114,97,110,111
kw105_2: .byte 224,166,184,224,166,176,224,166,190,224,166,168,224,167,139
kw106_0: .byte 115,101,108,101,99,116,51
kw106_1: .byte 98,97,99,104,97,105,51
kw106_2: .byte 224,166,172,224,166,190,224,166,155,224,166,190,224,166,135,224,167,169
kw107_0: .byte 115,101,108,101,99,116,52
kw107_1: .byte 98,97,99,104,97,105,52
kw107_2: .byte 224,166,172,224,166,190,224,166,155,224,166,190,224,166,135,224,167,170
kw108_0: .byte 99,97,108,108,95,112,116,114,50
kw108_1: .byte 116,104,105,107,97,110,97,95,100,97,107,111,50
kw108_2: .byte 224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190,95,224,166,161,224,166,190,224,166,149,224,167,139,224,167,168
kw109_0: .byte 102,110,95,99,111,100,101
kw109_1: .byte 107,97,106,95,99,111,100,101
kw109_2: .byte 224,166,149,224,166,190,224,166,156,95,224,166,149,224,167,139,224,166,161
kw110_0: .byte 102,110,95,101,110,118
kw110_1: .byte 107,97,106,95,112,111,114,105,98,101,115,104
kw110_2: .byte 224,166,149,224,166,190,224,166,156,95,224,166,170,224,166,176,224,166,191,224,166,172,224,167,135,224,166,182
kw111_0: .byte 99,97,108,108,95,112,116,114,51
kw111_1: .byte 116,104,105,107,97,110,97,95,100,97,107,111,51
kw111_2: .byte 224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190,95,224,166,161,224,166,190,224,166,149,224,167,139,224,167,169
kw112_0: .byte 108,111,97,100,54,52,95,98,121,116,101
kw112_1: .byte 112,111,114,111,54,52,95,98,121,116,101
kw112_2: .byte 224,166,170,224,166,161,224,166,188,224,167,139,224,167,172,224,167,170,95,224,166,172,224,166,190,224,166,135,224,166,159
kw113_0: .byte 115,116,111,114,101,54,52,95,98,121,116,101
kw113_1: .byte 108,101,107,104,111,54,52,95,98,121,116,101
kw113_2: .byte 224,166,178,224,167,135,224,166,150,224,167,139,224,167,172,224,167,170,95,224,166,172,224,166,190,224,166,135,224,166,159
kw114_0: .byte 115,116,114,105,110,103,95,115,108,105,99,101
kw114_1: .byte 110,105,106,108,101,107,104,97,95,116,117,107,114,111
kw114_2: .byte 224,166,168,224,166,191,224,166,156,224,166,178,224,167,135,224,166,150,224,166,190,95,224,166,159,224,167,129,224,166,149,224,166,176,224,167,139
kw115_0: .byte 99,97,108,108,95,112,116,114,52
kw115_1: .byte 116,104,105,107,97,110,97,95,100,97,107,111,52
kw115_2: .byte 224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190,95,224,166,161,224,166,190,224,166,149,224,167,139,224,167,170
kw116_0: .byte 99,97,108,108,95,112,116,114,53
kw116_1: .byte 116,104,105,107,97,110,97,95,100,97,107,111,53
kw116_2: .byte 224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190,95,224,166,161,224,166,190,224,166,149,224,167,139,224,167,171
kw117_0: .byte 99,97,108,108,95,112,116,114,54
kw117_1: .byte 116,104,105,107,97,110,97,95,100,97,107,111,54
kw117_2: .byte 224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190,95,224,166,161,224,166,190,224,166,149,224,167,139,224,167,172
kw118_0: .byte 99,97,108,108,95,112,116,114,55
kw118_1: .byte 116,104,105,107,97,110,97,95,100,97,107,111,55
kw118_2: .byte 224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190,95,224,166,161,224,166,190,224,166,149,224,167,139,224,167,173
kw119_0: .byte 99,97,108,108,95,112,116,114,56
kw119_1: .byte 116,104,105,107,97,110,97,95,100,97,107,111,56
kw119_2: .byte 224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190,95,224,166,161,224,166,190,224,166,149,224,167,139,224,167,174
kw120_0: .byte 100,108,95,99,97,108,108,54
kw120_1: .byte 100,108,95,100,97,107,54
kw120_2: .byte 224,166,178,224,166,190,224,166,135,224,166,172,224,167,141,224,166,176,224,167,135,224,166,176,224,166,191,95,224,166,161,224,166,190,224,166,149,224,167,172
kw121_0: .byte 100,108,95,99,97,108,108,55
kw121_1: .byte 100,108,95,100,97,107,55
kw121_2: .byte 224,166,178,224,166,190,224,166,135,224,166,172,224,167,141,224,166,176,224,167,135,224,166,176,224,166,191,95,224,166,161,224,166,190,224,166,149,224,167,173
kw122_0: .byte 100,108,95,99,97,108,108,56
kw122_1: .byte 100,108,95,100,97,107,56
kw122_2: .byte 224,166,178,224,166,190,224,166,135,224,166,172,224,167,141,224,166,176,224,167,135,224,166,176,224,166,191,95,224,166,161,224,166,190,224,166,149,224,167,174
kw123_0: .byte 100,108,95,99,97,108,108,52
kw123_1: .byte 100,108,95,100,97,107,52
kw123_2: .byte 224,166,178,224,166,190,224,166,135,224,166,172,224,167,141,224,166,176,224,167,135,224,166,176,224,166,191,95,224,166,161,224,166,190,224,166,149,224,167,170
kw124_0: .byte 100,108,95,99,97,108,108,53
kw124_1: .byte 100,108,95,100,97,107,53
kw124_2: .byte 224,166,178,224,166,190,224,166,135,224,166,172,224,167,141,224,166,176,224,167,135,224,166,176,224,166,191,95,224,166,161,224,166,190,224,166,149,224,167,171
kw125_0: .byte 119,114,97,112,112,105,110,103,95,97,100,100
kw125_1: .byte 109,111,114,97,110,111,95,106,111,103
kw125_2: .byte 224,166,174,224,167,139,224,166,161,224,166,188,224,166,190,224,166,168,224,167,139,95,224,166,175,224,167,139,224,166,151
kw126_0: .byte 119,114,97,112,112,105,110,103,95,115,117,98
kw126_1: .byte 109,111,114,97,110,111,95,98,105,121,111,103
kw126_2: .byte 224,166,174,224,167,139,224,166,161,224,166,188,224,166,190,224,166,168,224,167,139,95,224,166,172,224,166,191,224,166,175,224,166,188,224,167,139,224,166,151
kw127_0: .byte 119,114,97,112,112,105,110,103,95,109,117,108
kw127_1: .byte 109,111,114,97,110,111,95,103,117,110
kw127_2: .byte 224,166,174,224,167,139,224,166,161,224,166,188,224,166,190,224,166,168,224,167,139,95,224,166,151,224,167,129,224,166,163
kw128_0: .byte 119,114,97,112,112,105,110,103,95,110,101,103
kw128_1: .byte 109,111,114,97,110,111,95,114,105,110,97,116,116,111,107
kw128_2: .byte 224,166,174,224,167,139,224,166,161,224,166,188,224,166,190,224,166,168,224,167,139,95,224,166,139,224,166,163,224,166,190,224,166,164,224,167,141,224,166,174,224,166,149
kw129_0: .byte 100,114,111,112,95,105,110,95,112,108,97,99,101
kw129_1: .byte 106,97,121,103,97,121,95,102,101,108,101,95,100,97,111
kw129_2: .byte 224,166,156,224,166,190,224,166,175,224,166,188,224,166,151,224,166,190,224,166,175,224,166,188,95,224,166,171,224,167,135,224,166,178,224,167,135,95,224,166,166,224,166,190,224,166,147
kw130_0: .byte 109,101,109,99,104,114,95,115,105,109,100
kw130_1: .byte 115,105,109,100,95,109,101,109,99,104,114
kw130_2: .byte 224,166,184,224,166,191,224,166,174,224,166,161,95,224,166,174,224,167,135,224,166,174,224,166,154,224,166,176
kw131_0: .byte 116,122,99,110,116
kw131_1: .byte 112,105,99,104,111,110,101,114,95,115,104,117,110,110,111
kw131_2: .byte 224,166,170,224,167,135,224,166,155,224,166,168,224,167,135,224,166,176,95,224,166,182,224,167,130,224,166,168,224,167,141,224,166,175
kw132_0: .byte 112,111,112,99,110,116
kw132_1: .byte 98,105,116,95,103,111,110,111,110,97
kw132_2: .byte 224,166,172,224,166,191,224,166,159,95,224,166,151,224,166,163,224,166,168,224,166,190
kw133_0: .byte 99,97,108,108,95,112,116,114,48
kw133_1: .byte 116,104,105,107,97,110,97,95,100,97,107,111,48
kw133_2: .byte 224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190,95,224,166,161,224,166,190,224,166,149,224,167,139,224,167,166
kw134_0: .byte 116,108,115,95,98,97,115,101
kw134_1: .byte 115,117,116,97,95,98,104,105,116,116,105
kw134_2: .byte 224,166,184,224,167,129,224,166,164,224,166,190,95,224,166,173,224,166,191,224,166,164,224,167,141,224,166,164,224,166,191
kw135_0: .byte 116,104,114,101,97,100,95,115,112,97,119,110,95,115,105,122,101,100
kw135_1: .byte 115,117,116,97,95,99,104,97,108,117,95,97,107,97,114
kw135_2: .byte 224,166,184,224,167,129,224,166,164,224,166,190,95,224,166,154,224,166,190,224,166,178,224,167,129,95,224,166,134,224,166,149,224,166,190,224,166,176
kw136_0: .byte 119,114,97,112,112,105,110,103,95,115,104,108
kw136_1: .byte 109,111,114,97,110,111,95,98,97,109,101
kw136_2: .byte 224,166,174,224,167,139,224,166,161,224,166,188,224,166,190,224,166,168,224,167,139,95,224,166,172,224,166,190,224,166,174,224,167,135
kw137_0: .byte 119,114,97,112,112,105,110,103,95,115,104,114
kw137_1: .byte 109,111,114,97,110,111,95,100,97,110,101
kw137_2: .byte 224,166,174,224,167,139,224,166,161,224,166,188,224,166,190,224,166,168,224,167,139,95,224,166,161,224,166,190,224,166,168,224,167,135
# CL53 package-private field: priv_pkg / package_gopon / প্যাকেজ_গোপন
kw138_0: .byte 112,114,105,118,95,112,107,103
kw138_1: .byte 112,97,99,107,97,103,101,95,103,111,112,111,110
kw138_2: .byte 224,166,170,224,167,141,224,166,175,224,166,190,224,166,149,224,167,135,224,166,156,95,224,166,151,224,167,139,224,166,170,224,166,168
# R35 host_thread_syms (kw139; kw138 is CL53 priv_pkg)
kw139_0: .byte 104,111,115,116,95,116,104,114,101,97,100,95,115,121,109,115
kw139_1: .byte 104,111,115,116,95,115,117,116,97,95,99,104,105,110,110,111
kw139_2: .byte 224,166,185,224,167,139,224,166,184,224,167,141,224,166,159,95,224,166,184,224,167,129,224,166,164,224,166,190,95,224,166,154,224,166,191,224,166,185,224,167,141,224,166,168
# TK4/TK10 kw144-146
kw144_0: .byte 116,97,115,107,95,105,115,95,102,105,110,105,115,104,101,100
kw144_1: .byte 107,97,106,95,115,104,101,115,104,95,107,105
kw144_2: .byte 224,166,149,224,166,190,224,166,156,95,224,166,182,224,167,135,224,166,183,95,224,166,149,224,166,191
kw145_0: .byte 116,97,115,107,95,105,115,95,99,97,110,99,101,108,108,101,100
kw145_1: .byte 107,97,106,95,98,97,116,105,108,95,107,105
kw145_2: .byte 224,166,149,224,166,190,224,166,156,95,224,166,172,224,166,190,224,166,164,224,166,191,224,166,178,95,224,166,149,224,166,191
kw146_0: .byte 115,116,114,95,102,114,111,109,95,98,121,116,101,115
kw146_1: .byte 108,101,107,104,97,95,98,97,105,116,95,116,104,101,107,101
kw146_2: .byte 224,166,178,224,167,135,224,166,150,224,166,190,95,224,166,172,224,166,190,224,166,135,224,166,159,95,224,166,165,224,167,135,224,166,149,224,167,135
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
 .quad kw11_0,3,11
 .quad kw11_1,8,11
 .quad kw11_2,18,11
 .quad kw12_0,4,12
 .quad kw12_1,3,12
 .quad kw12_2,9,12
 .quad kw13_0,6,13
 .quad kw13_1,7,13
 .quad kw13_2,18,13
 .quad kw14_0,4,14
 .quad kw14_1,6,14
 .quad kw14_2,18,14
 .quad kw15_0,5,15
 .quad kw15_1,5,15
 .quad kw15_2,15,15
 .quad kw16_0,3,16
 .quad kw16_1,5,16
 .quad kw16_2,12,16
 .quad kw17_0,6,17
 .quad kw17_1,7,17
 .quad kw17_2,18,17
 .quad kw18_0,4,18
 .quad kw18_1,5,18
 .quad kw18_2,12,18
 .quad kw19_0,4,19
 .quad kw19_1,3,19
 .quad kw19_2,9,19
 .quad kw20_0,6,20
 .quad kw20_1,7,20
 .quad kw20_2,15,20
 .quad kw21_0,2,21
 .quad kw21_1,4,21
 .quad kw21_2,9,21
 .quad kw22_0,3,22
 .quad kw22_1,4,22
 .quad kw22_2,9,22
 .quad kw23_0,3,23
 .quad kw23_1,7,23
 .quad kw23_2,21,23
 .quad kw24_0,7,24
 .quad kw24_1,10,24
 .quad kw24_2,27,24
 .quad kw25_0,5,25
 .quad kw25_1,5,25
 .quad kw25_2,15,25
 .quad kw26_0,6,26
 .quad kw26_1,6,26
 .quad kw26_2,15,26
 .quad kw27_0,6,27
 .quad kw27_1,6,27
 .quad kw27_2,18,27
 .quad kw28_0,7,28
 .quad kw28_1,7,28
 .quad kw28_2,18,28
 .quad kw29_0,3,29
 .quad kw29_1,5,29
 .quad kw29_2,18,29
 .quad kw30_0,4,30
 .quad kw30_1,10,30
 .quad kw30_2,30,30
 .quad kw31_0,7,31
 .quad kw31_1,13,31
 .quad kw31_2,30,31
 .quad kw32_0,4,32
 .quad kw32_1,8,32
 .quad kw32_2,15,32
 .quad kw33_0,6,33
 .quad kw33_1,8,33
 .quad kw33_2,21,33
 .quad kw34_0,5,34
 .quad kw34_1,11,34
 .quad kw34_2,22,34
 .quad kw35_0,3,35
 .quad kw35_1,6,35
 .quad kw35_2,15,35
 .quad kw36_0,3,36
 .quad kw36_1,8,36
 .quad kw36_2,21,36
 .quad kw37_0,6,37
 .quad kw37_1,10,37
 .quad kw37_2,18,37
 .quad kw38_0,6,38
 .quad kw38_1,7,38
 .quad kw38_2,18,38
 .quad kw39_0,4,39
 .quad kw39_1,5,39
 .quad kw39_2,12,39
 .quad kw40_0,5,40
 .quad kw40_1,3,40
 .quad kw40_2,9,40
 .quad kw41_0,4,41
 .quad kw41_1,10,41
 .quad kw41_2,30,41
 .quad kw42_0,3,42
 .quad kw42_1,5,42
 .quad kw42_2,12,42
 .quad kw43_0,4,43
 .quad kw43_1,4,43
 .quad kw43_2,12,43
 .quad kw44_0,4,44
 .quad kw44_1,3,44
 .quad kw44_2,9,44
 .quad kw45_0,8,45
 .quad kw45_1,11,45
 .quad kw45_2,30,45
 .quad kw46_0,11,46
 .quad kw46_1,13,46
 .quad kw46_2,31,46
 .quad kw47_0,12,47
 .quad kw47_1,14,47
 .quad kw47_2,31,47
 .quad kw48_0,10,48
 .quad kw48_1,12,48
 .quad kw48_2,28,48
 .quad kw49_0,10,49
 .quad kw49_1,14,49
 .quad kw49_2,28,49
 .quad kw50_0,11,50
 .quad kw50_1,19,50
 .quad kw50_2,37,50
 .quad kw51_0,7,51
 .quad kw51_1,11,51
 .quad kw51_2,34,51
 .quad kw52_0,8,52
 .quad kw52_1,12,52
 .quad kw52_2,31,52
 .quad kw53_0,9,53
 .quad kw53_1,11,53
 .quad kw53_2,40,53
 .quad kw54_0,5,54
 .quad kw54_1,4,54
 .quad kw54_2,15,54
 .quad kw55_0,12,55
 .quad kw55_1,12,55
 .quad kw55_2,28,55
 .quad kw56_0,12,56
 .quad kw56_1,10,56
 .quad kw56_2,22,56
 .quad kw57_0,12,57
 .quad kw57_1,10,57
 .quad kw57_2,25,57
 .quad kw58_0,3,58
 .quad kw58_1,8,58
 .quad kw58_2,15,58
 .quad kw59_0,10,59
 .quad kw59_1,13,59
 .quad kw59_2,31,59
 .quad kw60_0,8,60
 .quad kw60_1,12,60
 .quad kw60_2,34,60
 .quad kw61_0,4,61
 .quad kw61_1,8,61
 .quad kw61_2,24,61
 .quad kw62_0,5,62
 .quad kw62_1,8,62
 .quad kw62_2,18,62
 .quad kw63_0,5,63
 .quad kw63_1,7,63
 .quad kw63_2,21,63
 .quad kw64_0,6,64
 .quad kw64_1,10,64
 .quad kw64_2,21,64
 .quad kw65_0,4,65
 .quad kw65_1,6,65
 .quad kw65_2,15,65
 .quad kw66_0,8,66
 .quad kw66_1,11,66
 .quad kw66_2,31,66
 .quad kw67_0,10,67
 .quad kw67_1,9,67
 .quad kw67_2,19,67
 .quad kw68_0,10,68
 .quad kw68_1,7,68
 .quad kw68_2,24,68
 .quad kw69_0,10,69
 .quad kw69_1,5,69
 .quad kw69_2,12,69
 .quad kw70_0,10,70
 .quad kw70_1,6,70
 .quad kw70_2,15,70
 .quad kw71_0,5,71
 .quad kw71_1,5,71
 .quad kw71_2,12,71
 .quad kw72_0,8,72
 .quad kw72_1,6,72
 .quad kw72_2,12,72
 .quad kw73_0,4,73
 .quad kw73_1,5,73
 .quad kw73_2,12,73
 .quad kw74_0,6,74
 .quad kw74_1,9,74
 .quad kw74_2,22,74
 .quad kw75_0,3,75
 .quad kw75_1,10,75
 .quad kw75_2,21,75
 .quad kw76_0,8,76
 .quad kw76_1,14,76
 .quad kw76_2,31,76
 .quad kw77_0,8,77
 .quad kw77_1,14,77
 .quad kw77_2,31,77
 .quad kw78_0,4,78
 .quad kw78_1,6,78
 .quad kw78_2,18,78
 .quad kw79_0,5,79
 .quad kw79_1,5,79
 .quad kw79_2,15,79
 .quad kw80_0,2,80
 .quad kw80_1,9,80
 .quad kw80_2,21,80
 .quad kw81_0,3,81
 .quad kw81_1,10,81
 .quad kw81_2,24,81
 .quad kw82_0,3,82
 .quad kw82_1,10,82
 .quad kw82_2,24,82
 .quad kw83_0,2,83
 .quad kw83_1,10,83
 .quad kw83_2,24,83
 .quad kw84_0,3,84
 .quad kw84_1,11,84
 .quad kw84_2,27,84
 .quad kw85_0,3,85
 .quad kw85_1,11,85
 .quad kw85_2,27,85
 .quad kw86_0,3,86
 .quad kw86_1,11,86
 .quad kw86_2,27,86
 .quad kw87_0,5,87
 .quad kw87_1,12,87
 .quad kw87_2,30,87
 .quad kw88_0,5,88
 .quad kw88_1,18,88
 .quad kw88_2,45,88
 .quad kw89_0,4,89
 .quad kw89_1,6,89
 .quad kw89_2,15,89
 .quad kw90_0,3,90
 .quad kw90_1,10,90
 .quad kw90_2,21,90
 .quad kw91_0,5,91
 .quad kw91_1,12,91
 .quad kw91_2,28,91
 .quad kw92_0,5,92
 .quad kw92_1,12,92
 .quad kw92_2,25,92
 .quad kw93_0,9,93
 .quad kw93_1,11,93
 .quad kw93_2,25,93
 .quad kw94_0,7,94
 .quad kw94_1,11,94
 .quad kw94_2,25,94
 .quad kw95_0,14,95
 .quad kw95_1,16,95
 .quad kw95_2,35,95
 .quad kw96_0,9,96
 .quad kw96_1,9,96
 .quad kw96_2,34,96
 .quad kw97_0,13,97
 .quad kw97_1,17,97
 .quad kw97_2,53,97
 .quad kw98_0,8,98
 .quad kw98_1,14,98
 .quad kw98_2,31,98
 .quad kw99_0,8,99
 .quad kw99_1,14,99
 .quad kw99_2,31,99
 .quad kw100_0,5,100
 .quad kw100_1,5,100
 .quad kw100_2,21,100
 .quad kw101_0,12,101
 .quad kw101_1,11,101
 .quad kw101_2,31,101
 .quad kw102_0,11,102
 .quad kw102_1,9,102
 .quad kw102_2,25,102
 .quad kw103_0,7,103
 .quad kw103_1,7,103
 .quad kw103_2,18,103
 .quad kw104_0,6,104
 .quad kw104_1,5,104
 .quad kw104_2,15,104
 .quad kw105_0,4,105
 .quad kw105_1,6,105
 .quad kw105_2,15,105
 .quad kw106_0,7,106
 .quad kw106_1,7,106
 .quad kw106_2,18,106
 .quad kw107_0,7,107
 .quad kw107_1,7,107
 .quad kw107_2,18,107
 .quad kw108_0,9,108
 .quad kw108_1,13,108
 .quad kw108_2,34,108
 .quad kw109_0,7,109
 .quad kw109_1,8,109
 .quad kw109_2,19,109
 .quad kw110_0,6,110
 .quad kw110_1,12,110
 .quad kw110_2,28,110
 .quad kw111_0,9,111
 .quad kw111_1,13,111
 .quad kw111_2,34,111
 .quad kw112_0,11,112
 .quad kw112_1,11,112
 .quad kw112_2,31,112
 .quad kw113_0,12,113
 .quad kw113_1,12,113
 .quad kw113_2,31,113
 .quad kw114_0,12,114
 .quad kw114_1,14,114
 .quad kw114_2,37,114
 .quad kw115_0,9,115
 .quad kw115_1,13,115
 .quad kw115_2,34,115
 .quad kw116_0,9,116
 .quad kw116_1,13,116
 .quad kw116_2,34,116
 .quad kw117_0,9,117
 .quad kw117_1,13,117
 .quad kw117_2,34,117
 .quad kw118_0,9,118
 .quad kw118_1,13,118
 .quad kw118_2,34,118
 .quad kw119_0,9,119
 .quad kw119_1,13,119
 .quad kw119_2,34,119
 .quad kw120_0,8,120
 .quad kw120_1,7,120
 .quad kw120_2,40,120
 .quad kw121_0,8,121
 .quad kw121_1,7,121
 .quad kw121_2,40,121
 .quad kw122_0,8,122
 .quad kw122_1,7,122
 .quad kw122_2,40,122
 .quad kw123_0,8,123
 .quad kw123_1,7,123
 .quad kw123_2,40,123
 .quad kw124_0,8,124
 .quad kw124_1,7,124
 .quad kw124_2,40,124
 .quad kw125_0,12,125
 .quad kw125_1,10,125
 .quad kw125_2,31,125
 .quad kw126_0,12,126
 .quad kw126_1,12,126
 .quad kw126_2,40,126
 .quad kw127_0,12,127
 .quad kw127_1,10,127
 .quad kw127_2,31,127
 .quad kw128_0,12,128
 .quad kw128_1,15,128
 .quad kw128_2,43,128
 .quad kw129_0,13,129
 .quad kw129_1,15,129
 .quad kw129_2,47,129
 .quad kw130_0,11,130
 .quad kw130_1,11,130
 .quad kw130_2,28,130
 .quad kw131_0,5,131
 .quad kw131_1,15,131
 .quad kw131_2,34,131
 .quad kw132_0,6,132
 .quad kw132_1,10,132
 .quad kw132_2,22,132
 .quad kw133_0,9,133
 .quad kw133_1,13,133
 .quad kw133_2,34,133
 .quad kw134_0,8,134
 .quad kw134_1,11,134
 .quad kw134_2,31,134
 .quad kw135_0,18,135
 .quad kw135_1,15,135
 .quad kw135_2,38,135
 .quad kw136_0,12,136
 .quad kw136_1,11,136
 .quad kw136_2,34,136
 .quad kw137_0,12,137
 .quad kw137_1,11,137
 .quad kw137_2,34,137
 .quad kw138_0,8,138
 .quad kw138_1,13,138
 .quad kw138_2,34,138
 .quad kw139_0,16,139
 .quad kw139_1,16,139
 .quad kw139_2,44,139
 .quad kw144_0,16,144
 .quad kw144_1,12,144
 .quad kw144_2,26,144
 .quad kw145_0,17,145
 .quad kw145_1,12,145
 .quad kw145_2,32,145
 .quad kw146_0,14,146
 .quad kw146_1,16,146
 .quad kw146_2,38,146
kwtab_end:
    .bss
spawn_sized: .quad 0
pos: .quad 0; endp: .quad 0; outfd: .quad 0; outpos: .quad 0
varcount: .quad 0; labelctr: .quad 0
curfnid: .quad 0; temp_used: .quad 0; flushctr: .quad 0
prolog_pos: .quad 0; prolog_flush: .quad 0; prolog_len: .quad 0
const_valid: .quad 0; const_val: .quad 0; temp_depth: .quad 0
cond_armed: .quad 0; cond_done: .quad 0; cond_label: .quad 0; cond_prefix: .quad 0
cond_positive: .quad 0; cmov_active: .quad 0; cmov_dst: .quad 0
cmov_kind: .quad 0; cmov_val: .quad 0; cmov_end: .quad 0; cmov_idx: .quad 0; cmov_rhs_idx: .quad 0
inline_budget: .quad 0
simple_scan_only: .quad 0; simple_kind: .quad 0; simple_val: .quad 0; simple_disp: .quad 0
err_en: .quad 0; err_bn: .quad 0; err_bl: .quad 0
lang_lit: .quad 0; lang_litval: .quad 0
lang_syn_cat: .quad 0; lang_syn_n: .quad 0; lang_syn_ek: .quad 0; lang_syn_ea: .quad 0
lang_syn_t: .skip 64; lang_syn_a: .skip 64; var_elem: .skip 8000; var_elem_aux: .skip 8000
inline_param_pending: .quad 0; dead_let_cur: .quad 0
expr_type: .quad 0; match_value_mode: .quad 0; new_type: .quad 0; new_mut: .quad 0; new_arrlen: .quad 0
nextslot: .quad 0; maxslot: .quad 0; regcount: .quad 0; maxregcount: .quad 0; force_frame: .quad 0
borrowed_bitmap: .quad 0; lastvar: .quad 0; parsed_arrlen: .quad 0
# float xmm state: f64 vars xmm8-15 (slot 5000-5007), dest-directed exprs
fpeek_len: .quad 0; fpeek_idx: .quad 0
xmmcount: .quad 0; fdest: .quad 0; fdest_done: .quad 0; fscratch_mask: .quad 0; fskip_store: .quad 0
fborrow_count: .quad 0; fborrow_overflow: .quad 0
fborrow_ptrs: .skip 64*8; fborrow_lens: .skip 64*8
fdest_depth: .quad 0; fdest_stack: .skip 64*8
let_type: .quad 0; let_arrlen: .quad 0; fn_ret_type: .quad 0
param_count: .quad 0; param_types: .skip 12*8; fncount: .quad 0; param_words: .quad 0
unsafe_depth: .quad 0; fn_unsafe: .quad 0; fn_inline_mark: .quad 0; borrow_mode: .quad 0; borrow_target: .quad 0; callborrow_count: .quad 0
callborrows: .skip 64*8; callborrow_mut: .skip 64*8
expr_aux: .quad 0; parsed_aux: .quad 0; let_aux: .quad 0; fn_ret_aux: .quad 0
param_auxs: .skip 12*8; new_size: .quad 0; decl_base: .quad 0; decl_count: .quad 0
structcount: .quad 0; enumcount: .quad 0; member_type: .quad 0; strctr: .quad 0
member_aux: .quad 0; member_off: .quad 0; member_size: .quad 0
ctor_type: .quad 0; ctor_tag: .quad 0
structs: .skip 256*1792; enums: .skip 256*1792
poolcount: .quad 0; typepool: .skip 512*64
intern_x1: .quad 0; intern_x2: .quad 0; for_lt_depth: .quad 0
sig_in_n: .quad 0; sig_in_kinds: .skip 3*8; sig_in_auxes: .skip 3*8
sig_in_ret: .quad 0; sig_in_retaux: .quad 0
pf_tmp_aux: .quad 0; pf_tmp_midx: .quad 0; pf_tmp_slot: .quad 0; pf_tmp_size: .quad 0; pf_tmp_turbo: .quad 0
subst_n: .quad 0; subst_kind: .skip 4*8; subst_aux: .skip 4*8
idir_sv_kind: .skip 4*8; idir_sv_aux: .skip 4*8; bi_cast_close: .quad 0; expr_unused: .quad 0
gp_n: .quad 0; gp_ptrs: .skip 4*8; gp_lens: .skip 4*8; gp_concrete: .quad 0
inst_n: .quad 0; inst_kind: .skip 4*8; inst_aux: .skip 4*8
hint_kind: .quad 0; hint_aux: .quad 0
num_ubits: .quad 0; num_uover: .quad 0 # CL19 u64 literal accumulation
gen_nparams: .quad 0; gen_name_ptrs: .skip 2*8; gen_name_lens: .skip 2*8
gen_explicit: .quad 0
exp_n: .quad 0; exp_kind: .skip 2*8; exp_aux: .skip 2*8
cur_sret_slot: .quad 0; cur_sret_size: .quad 0; fn_sret_size: .quad 0
size_depth: .quad 0
fn_is_decl: .quad 0
ffi_name_ptr: .quad 0; ffi_name_len: .quad 0
ffi_kind_arr: .skip 16384*8 # per-fn kind, indexed *8 (was 16384 bytes = 2048 entries)
ffi_wide_arr: .skip 16384*8 # packed param 7/8 types for wide extern imports
ret_label: .quad 0; ret_prefix: .quad 0; inline_active: .quad 0
hot_depth: .quad 0 # >0 inside inline-marked expansion
cp_llo: .quad 0; cp_lhi: .quad 0; cp_lf: .quad 0
cp_rlo: .quad 0; cp_rhi: .quad 0; cp_rf: .quad 0
cp_trunc_out: .quad 0; cp_trunc_flush: .quad 0
ret_jmp_start: .quad 0; ret_jmp_end: .quad 0; ret_jmp_flush: .quad 0
inline_body_ptr: .quad 0; inline_body_len: .quad 0; inline_elig: .quad 0
param_name_ptrs: .skip 12*8; param_name_lens: .skip 12*8
fns: .skip 16384*384
fn_param_x: .skip 16384*6*5*8 # CL14 params 6..11: type,aux,nameptr,namelen,lt per param
trm_param_x: .skip 64*8*6*2*8 # CL14 trait method params 6..11: type,aux
vars: .skip 256*64
loop_idx: .quad 0; loop_bound: .quad 0; loop_dirty: .quad 0
parse_depth: .quad 0
chk_idx: .quad 0; chk_limit: .quad 0; chk_gen: .quad 0 # chk_idx=pat_idx+1, 0=none
while_depth: .quad 0; if_depth: .quad 0
pat_kind: .quad 0; pat_idx: .quad 0; pat_slot: .quad 0; pat_const: .quad 0; pat_end: .quad 0
arr_base: .quad 0; arr_len: .quad 0; cur_assign_idx: .quad 0
nonneg: .skip 256*8; decldepth: .skip 256*8; declok: .skip 256*8
# interval analysis: rng_lo/hi/flags contiguous (snapshot copy), flags bit0 lo bit1 hi
rng_lo: .skip 256*8; rng_hi: .skip 256*8; rng_flags: .skip 256*8
elem_lo: .skip 256*8; elem_hi: .skip 256*8; elem_flags: .skip 256*8
rng_stamp: .skip 256*8; assign_gen: .quad 0
expr_lo: .quad 0; expr_hi: .quad 0; expr_flags: .quad 0
rhs_idx: .quad 0; lhs_idx: .quad 0; arr_idx: .quad 0
acc_first: .quad 0; acc_term_lo: .quad 0; acc_term_hi: .quad 0; acc_term_flags: .quad 0; acc_proven_flag: .quad 0
cond_proven_idx: .quad 0; cond_proven_const: .quad 0 # idx+1, 0=none
scan_assign_ptrs: .skip 64*8; scan_assign_lens: .skip 64*8; scan_assign_count: .quad 0
scan_let_ptrs: .skip 64*8; scan_let_lens: .skip 64*8; scan_let_count: .quad 0
scan_has_call: .quad 0; scan_has_borrow: .quad 0; scan_has_arrwrite: .quad 0
scan_has_deref: .quad 0; scan_has_unsafe: .quad 0; scan_overflow: .quad 0
scan_has_breakcont: .quad 0
loop_id: .quad 0; loop_rotate: .quad 0; loop_defer_base: .quad 0
loop_cont_used: .quad 0; loop_cont_pending: .quad 0
scan_target_ptr: .quad 0; scan_target_len: .quad 0; scan_target_count: .quad 0
scan_target_inc: .quad 0; scan_target_dec: .quad 0; scan_target_other: .quad 0
scan_target_nested: .quad 0; scan_target_acc: .quad 0; scan_body_start: .quad 0; scan_body_end: .quad 0
scan_cur_ptr: .quad 0; scan_cur_len: .quad 0; scan_block_kind: .skip 64*8
wp_idx: .quad 0; wp_kind: .quad 0; wp_bound: .quad 0; wp_k: .quad 0; wp_y_idx: .quad 0
wp_body_ptr: .quad 0; wp_trip: .quad 0; wp_lo: .quad 0; wp_hi: .quad 0; wp_flags: .quad 0
wp_proven_add: .quad 0; wp_pre_lo: .quad 0; wp_pre_hi: .quad 0; wp_pre_flags: .quad 0
legacy_idx: .quad 0; legacy_bound: .quad 0
frame_trip: .skip 16*8; frame_body_start: .skip 16*8; frame_body_end: .skip 16*8
frame_cond_idx: .skip 16*8; frame_rng: .skip 16*768*8
moved_flags: .skip 256*8
var_target: .skip 256*8; var_targ2: .skip 256*8; var_targ3: .skip 256*8; var_targ4: .skip 256*8
block_depth: .quad 0; field_mask: .skip 256*8; var_depth: .skip 256*8
expr_targ: .skip 4*8
pin_count: .quad 0; pin_idx: .skip 64*8
pm_count: .quad 0; pm_idx: .skip 64*8; pm_field: .skip 64*8; pm_type: .skip 64*8
cfg_depth: .quad 0; cfg_pool: .skip 128*65536
loop_cfg_depth: .quad 0; loop_cfg_stack: .skip 64*8; loop_cfg_n: .skip 64*8
loop_cfg_bflag: .skip 64*8; loop_cfg_cflag: .skip 64*8
defer_starts: .skip 256*8; defer_ends: .skip 256*8
defer_kinds: .skip 256*8; defer_vars: .skip 256*8; defer_auxs: .skip 256*8
defer_count: .quad 0; defer_base: .quad 0
# panic unwind state
panic_used: .quad 0; defer_thunk_ctr: .quad 0
defer_node_slots: .skip 256*8; defer_thunk_ids: .skip 256*8; defer_thunk_done: .skip 256*8
dropthunk_auxs: .skip 512*8; dropthunk_count: .quad 0; dropthunk_emitted: .quad 0
drop_depth: .quad 0; drop_stack_off: .quad 0
fn_body_end: .quad 0; lv_body_start: .quad 0; lv_name_ptr: .quad 0; lv_name_len: .quad 0; lv_used: .quad 0; lv_fallback: .quad 0; lv_nframes: .quad 0; lv_depth: .quad 0; lv_defer_emit: .quad 0
lv_frames: .skip 64*64
holder_field: .skip 1024*8; dj_stack: .skip 256*8; dj_depth: .quad 0; dropflag_slot: .skip 1024*8; dropflag_cand: .skip 1024*8
cur_param_count: .quad 0
expr_target: .quad 0; expr_origin: .quad 0; expr_pending: .quad 0
bare_src: .quad 0; ret_ref_param: .quad 0; cur_ret_ref: .quad 0
parsed_lt_ptr: .quad 0; parsed_lt_len: .quad 0
lt_decl_ptrs: .skip 2*8; lt_decl_lens: .skip 2*8; lt_decl_count: .quad 0
param_lt_ids: .skip 12*8; arg_targets: .skip 12*8
inpath: .quad 0; srclen: .quad 0; srcbase: .quad 0; explen: .quad 0
sp_buf: .quad 0; sp_off: .quad 0; sp_dir: .quad 0; sp_dirlen: .quad 0
# CL52 sized-cap diagnostic state + composed message buffers
mod_err_kind: .quad 0; mod_err_path: .quad 0; mod_err_pathlen: .quad 0
mod_err_size: .quad 0; mod_err_limit: .quad 0; mod_probe: .quad 0
cl52_msg_en: .skip 512; cl52_msg_bn: .skip 512; cl52_msg_bl: .skip 512
dedup_count: .quad 0; dedup_pairs: .skip 256*16; statbuf: .skip 144
tr_trait_count: .quad 0; tr_impl_count: .quad 0; tr_method_count: .quad 0
tr_ctx_kind: .quad 0; tr_ctx_aux: .quad 0; tr_ctx_trait: .quad 0; tr_ctx_recv: .quad 0
# SY2 method pre-registration: decl-mode sig-only parse, pending
# method entries (entry+72 pending, +80 source start), segment scan
tr_decl_mode: .quad 0; pf_decl_mode: .quad 0; emit_suppress: .quad 0
tr_method_mode: .quad 0; tr_scan_start: .quad 0; tr_scan_end: .quad 0
tr_sig_mode: .quad 0; tr_aux_out: .quad 0; tr_recv_mut: .quad 0
tr_call_fidx: .quad 0; tr_call_first: .quad 0; tr_call_words0: .quad 0
tr_recv_idx: .quad 0; tr_recv_kind: .quad 0; tr_bound_entry: .quad 0
tr_ov_hash: .quad 0; tr_ov_tk: .quad 0; tr_ov_taux: .quad 0
tr_ov_mptr: .quad 0; tr_ov_mlen: .quad 0; tr_ov_assoc: .quad 0
tr_ov_suppress: .quad 0; tr_recv_borrow: .quad 0
tr_arena_next: .quad 0
vt_count: .quad 0; vt_table: .skip 64*32
dyn_mptr: .quad 0; dyn_mlen: .quad 0
gen_bound_tmp: .skip 4*8
gen_bounds: .skip 16384*32 # per-fn generic bounds
# state
subst_self_kind: .quad 0; subst_self_aux: .quad 0; exp_offset: .quad 0
cur_trait_idx: .quad 0; assoc_out_kind: .quad 0; assoc_out_aux: .quad 0
assoc_owner: .quad 0; assoc_exp_kind: .quad 0; assoc_exp_aux: .quad 0
tr_super_n: .skip 32*8; tr_supers: .skip 32*4*8
tr_assoc_n: .skip 32*8; tr_assoc_ptrs: .skip 32*4*8; tr_assoc_lens: .skip 32*4*8
tr_assoc_pkind: .skip 32*4*8; tr_assoc_pptr: .skip 32*4*8; tr_assoc_plen: .skip 32*4*8
gat_arg_kind: .quad 0; gat_arg_aux: .quad 0; gat_pkind: .quad 0; gat_slot: .quad 0
gat_name_ptr: .quad 0; gat_name_len: .quad 0
tr_assoc_bounds: .skip 32*4*2*8
tr_assoc_impl_count: .quad 0; tr_assoc_impls: .skip 128*64
impl_gen_n: .quad 0; impl_gen_ptrs: .skip 2*8; impl_gen_lens: .skip 2*8
impl_gen_bounds: .skip 4*8
impl_bound_assoc_np: .skip 4*8; impl_bound_assoc_nl: .skip 4*8
impl_bound_assoc_ek: .skip 4*8; impl_bound_assoc_ea: .skip 4*8
meth_gen_n: .quad 0; meth_gen_ptrs: .skip 2*8; meth_gen_lens: .skip 2*8
meth_gen_bounds: .skip 4*8
meth_bound_assoc_np: .skip 4*8; meth_bound_assoc_nl: .skip 4*8
meth_bound_assoc_ek: .skip 4*8; meth_bound_assoc_ea: .skip 4*8
gp_tmp_n: .quad 0; gp_tmp_ptrs: .skip 2*8; gp_tmp_lens: .skip 2*8
gp_tmp_cmask: .quad 0; cg_isconst: .quad 0
gen_cmask: .quad 0; cg_turbo_cmask: .quad 0
gp_tmp_bounds: .skip 4*8
gp_tmp_assoc_np: .skip 4*8; gp_tmp_assoc_nl: .skip 4*8
gp_tmp_assoc_ek: .skip 4*8; gp_tmp_assoc_ea: .skip 4*8
# fn-indexed side tables sized to the 16384 fn cap (512->1024->2048
#->16384; writes past the table corrupted adjacent tables)
fn_bound_assoc_np: .skip 16384*4*8; fn_bound_assoc_nl: .skip 16384*4*8
fn_bound_assoc_ek: .skip 16384*4*8; fn_bound_assoc_ea: .skip 16384*4*8
tr_meth_assoc_np: .skip 64*8*4*8; tr_meth_assoc_nl: .skip 64*8*4*8
tr_meth_assoc_ek: .skip 64*8*4*8; tr_meth_assoc_ea: .skip 64*8*4*8
fn_srcbase: .skip 16384*8; fn_endp: .skip 16384*8; fn_origin: .skip 16384*8
fn_ctx_kind: .skip 16384*8; fn_ctx_aux: .skip 16384*8; fn_ctx_trait: .skip 16384*8
bound_src_bounds: .quad 0; bound_src_anp: .quad 0; bound_src_anl: .quad 0
bound_src_aek: .quad 0; bound_src_aea: .quad 0
dyn_found_entry: .quad 0; dyn_found_trait: .quad 0; dyn_flat_idx: .quad 0
tmpl_impl_n: .quad 0; tmpl_meth_n: .quad 0; tmpl_recv_idx: .quad 0
tr_traits: .skip 64*2048
tr_impls: .skip 512*128
tr_methods: .skip 4096*128
tr_arena: .skip 500000
srcbuf: .skip 8065536
expbuf: .skip 16000000
modbufs: .skip 128000000
pathbufs: .skip 139264
outbuf: .skip 1048576
# closures+async state
cur_async: .quad 0; fn_async_pending: .quad 0; last_bare_idx: .quad 0
async_await_count: .quad 0; async_fn_id: .quad 0; async_depth: .quad 0
async_save_tab: .skip 16*24
cur_fn_name_ptr: .quad 0; cur_fn_name_len: .quad 0
fn_async_arr: .skip 16384*8
genlen: .quad 0; genpos: .quad 0; genctr: .quad 0
cl_nparams: .quad 0; cl_ret: .quad 0; cl_ret_aux: .quad 0; cl_move: .quad 0
cl_param_ptrs: .skip 3*8; cl_param_lens: .skip 3*8; cl_param_types: .skip 3*8
cl_param_auxes: .skip 3*8; gen_active: .quad 0; cap_envwords: .quad 0
cap_count: .quad 0; cap_ptrs: .skip 32*8; cap_lens: .skip 32*8
cap_types: .skip 32*8; cap_idxs: .skip 32*8; cap_auxes: .skip 32*8
cap_modes: .skip 32*8; cap_words: .skip 32*8; cap_offs: .skip 32*8
cap_mut: .skip 32*8; cap_tgts: .skip 32*8
decl_count29: .quad 0; decl_ptrs29: .skip 64*8; decl_lens29: .skip 64*8
gen_name_buf: .skip 64
genbuf: .skip 2097152
# private-field origin state
seg_count: .quad 0; seg_tab: .skip 8192*24
seg_line_tab: .skip 8192*16
file_path_tab: .skip 256*16; file_path_arena: .skip 262144
file_path_len: .quad 0; diag_fid: .quad 0; diag_segstart: .quad 0
# CL53 package identity: fileid -> package id, vendor name intern
file_pkg_tab: .skip 256*8
vendor_pkg_tab: .skip 128*24; vendor_pkg_arena: .skip 8192
vendor_pkg_n: .quad 0; vendor_pkg_len: .quad 0
# slice A preprocessor state
ppbuf: .skip 16500000
pp_region: .skip 3801088
pp_outlen: .quad 0; pp_macro_n: .quad 0; pp_arm_n: .quad 0
pp_const_n: .quad 0; pp_cfn_n: .quad 0; pp_rename_n: .quad 0
pp_struct_n: .quad 0; pp_arena_len: .quad 0; pp_macro_depth: .quad 0
pp_hyg_n: .quad 0; pp_hyg_cnt: .quad 0; pp_hyg_body: .quad 0
pp_hyg_decl: .quad 0; pp_hyg_pstop: .quad 0; pp_hyg_active: .quad 0; pp_hyg_send: .quad 0
pp_fileid: .quad 0; pp_buf: .quad 0; pp_i: .quad 0; pp_brace: .quad 0
pp_prev: .quad 0; pp_angle: .quad 0; pp_paren: .quad 0
pp_res_off: .quad 0; pp_res_len: .quad 0; pp_pw_end: .quad 0
pp_static_n: .quad 0; pp_set_pending: .quad 0
pp_set_brace: .quad 0; pp_set_paren: .quad 0
pp_pend_derive: .quad 0; pp_pend_cfg: .quad 0
pp_pend_inline: .quad 0; pp_pend_pub: .quad 0; pp_pend_priv: .quad 0
pp_seg_base: .quad 0; pp_validate: .quad 0
pp_ce_buf: .quad 0; pp_ce_pos: .quad 0; pp_ce_end: .quad 0
pp_env_n: .quad 0; pp_ce_steps: .quad 0; pp_cfn_depth: .quad 0
pp_dbg_emitted: .quad 0; pp_target: .quad 0
pp_exec_sig: .quad 0; pp_exec_val: .quad 0; pp_exec_type: .quad 0
pp_ce_type: .quad 0; pp_cfg_pos: .quad 0; pp_saw_return: .quad 0
pp_ce_depth: .quad 0; pp_tmp: .quad 0
pp_reg_tbuf: .quad 0; pp_reg_toff: .quad 0; pp_reg_tlen: .quad 0
pp_try: .quad 0; pp_si_handled: .quad 0
pp_find_tab: .quad 0; pp_find_stride: .quad 0
pp_find_count: .quad 0; pp_find_fidoff: .quad 0
pp_mangle_buf: .skip 512
# CL1/CL4: segment-base override (start+1, 0=none), alias expansion
# depth, collector item fields (cat,start,end,cfg,ns,ne,flags,fnkw,
# sigend,genparam,kwpos), B-name table for decl readiness checks
pp_seg_override: .quad 0; pp_alias_depth: .quad 0
pp_it: .skip 16*8
pp_btab: .quad 0; pp_bcount: .quad 0
pp_refs_self: .quad 0; pp_refs_bflags: .quad 0
cur_file: .quad 0; arena_origin: .quad 0 # origin+1, 0=none
gen_org_count: .quad 0; gen_org_tab: .skip 8192*16
# safety state
lang_var_lt_ptr: .skip 256*8; lang_var_lt_len: .skip 256*8
lang_decl_lt_tab: .skip 2*256*8
lang_decl_lt_ptr: .skip 2*256*2*8; lang_decl_lt_len: .skip 2*256*2*8
lang_member_lt_ptr: .skip 2*256*32*8; lang_member_lt_len: .skip 2*256*32*8
lang_lt_edge_count: .quad 0; lang_lt_edges: .skip 32*4*8
lang_dc_depth: .quad 0; lang_dc_stack: .skip 64*4*8
lang_lb_count: .quad 0; lang_lb_overflow: .quad 0
lang_lb_ptrs: .skip 128*8; lang_lb_lens: .skip 128*8
lang_ann_lt_ptr: .quad 0; lang_ann_lt_len: .quad 0
lang_ret_lt_ptr: .quad 0; lang_ret_lt_len: .quad 0
lang_cur_origin: .quad 0; lang_cur_fn_idx: .quad 0
lang_recv_kind: .quad 0
lang_angle_open: .quad 0
lang_bound_tmp: .quad 0
lang_inline_param: .fill 256,8,0
# borrow certificate (--borrow-cert) state; bc_buf caps facts at
# 1MiB-512, the tail room holds the truncated/end lines.
bc_flag: .quad 0; bc_len: .quad 0; bc_trunc: .quad 0; bc_join_trunc: .quad 0
bc_loans: .quad 0; bc_invs: .quad 0; bc_joins: .quad 0; bc_lives: .quad 0
bc_line_start: .quad 0; bc_line_over: .quad 0; bc_ev_n: .quad 0
bc_pend_n: .quad 0; bc_pend_target: .quad 0
bc_action: .quad 0; bc_pend_action: .quad 0
outpath: .quad 0
bc_join_a: .skip 32; bc_join_b: .skip 32
bc_ev: .skip 256*64
bc_pend_ev: .skip 256*64
bc_dedup: .skip 16384*64
bc_pathbuf: .skip 4096
bc_buf: .skip 1048576
