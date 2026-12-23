# Pirbaba seed compiler module: modules (included by compiler/seed/main.s, in order).
# ---- mod/use imports ----
# Directive at brace depth 0: kw35 mod/module/মডিউল or kw36
# use/byabohar/ব্যবহার, then path (:: path)* ; -- file text spliced at
# top level into expbuf before parsing, each file once (dedup by
# st_dev+st_ino, so repeats/cycles splice once). Search order:
# <dir>/<path>.prr, <dir>/std/<name>.prr, std/<name>.prr (cwd),
# <dir>/../std/<name>.prr, then vendor/<name>/src/lib.prr and
# vendor/<name>/lib.prr (fetched deps; <dir>, cwd, <dir>/../../); <path> is the:: path as directories,
# <name> its last segment, <dir> the importing file's directory.
mod_die_syntax: # rdi buf rsi off
    lea m_syn_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_syn_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_syn_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp mod_die_go
mod_die_notfound:
    lea m_mod_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_mod_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_mod_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp mod_die_go
# CL52: caps are entry/module file 8000000, expanded 16000000,
# preprocessed 16000000. Sized diagnostics name file+size+limit;
# depth/count/segment/path caps are separate fixed kinds.
msg_puts: # rdi dst rsi cstr -> rax end (NUL-terminated)
    mov %rdi,%rax
1:  movzbq (%rsi),%rcx; mov %cl,(%rax); test %rcx,%rcx; jz 2f
    inc %rax; inc %rsi; jmp 1b
2:  ret
msg_putn: # rdi dst rsi ptr rdx len -> rax end
    mov %rdi,%rax; xor %rcx,%rcx
1:  cmp %rdx,%rcx; jae 2f
    movzbq (%rsi,%rcx),%r8; mov %r8b,(%rax,%rcx); inc %rcx; jmp 1b
2:  add %rdx,%rax; movb $0,(%rax); ret
msg_putnum: # rdi dst rsi unsigned -> rax end
    push %rbx; push %r12; mov %rdi,%rbx; mov %rsi,%rax
    sub $32,%rsp; lea 32(%rsp),%r12; mov $10,%rcx
1:  xor %rdx,%rdx; div %rcx; add $48,%dl; dec %r12; mov %dl,(%r12)
    test %rax,%rax; jnz 1b
    lea 32(%rsp),%rdx; sub %r12,%rdx
    mov %rbx,%rdi; mov %r12,%rsi; call msg_putn
    add $32,%rsp; pop %r12; pop %rbx; ret
# compose one sized line: rdi dst, globals mod_err_*; piece
# pointers in rsi (head), rdx (mid, after path), rcx (tail1
# before limit), r8 (tail2). Path omitted when pathlen==0
# (mid then also omitted by caller passing m_space-free pieces:
# callers pass mid only when a path is present via mod_err_mid).
msg_sized: # rdi dst rsi head rdx mid rcx tail1 r8 tail2
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13; push %r14
    mov %rdx,-8(%rbp); mov %rcx,-16(%rbp); mov %r8,-24(%rbp)
    call msg_puts; mov %rax,%rbx
    cmpq $0,mod_err_pathlen(%rip); je 1f
    mov %rbx,%rdi; mov mod_err_path(%rip),%rsi
    mov mod_err_pathlen(%rip),%rdx; call msg_putn; mov %rax,%rbx
    mov %rbx,%rdi; mov -8(%rbp),%rsi; call msg_puts; mov %rax,%rbx
1:  mov %rbx,%rdi; mov mod_err_size(%rip),%rsi; call msg_putnum
    mov %rax,%rdi; mov -16(%rbp),%rsi; call msg_puts
    mov %rax,%rdi; mov mod_err_limit(%rip),%rsi; call msg_putnum
    mov %rax,%rdi; mov -24(%rbp),%rsi; call msg_puts
    pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
mod_die_sized: # rdi buf rsi off; globals mod_err_kind 2 file / 5 expanded
    push %rdi; push %rsi
    cmpq $5,mod_err_kind(%rip); je mod_die_exp_msg
    lea cl52_msg_en(%rip),%rdi; lea m_big_en1(%rip),%rsi
    lea m_big_en2(%rip),%rdx; lea m_big_en3(%rip),%rcx
    lea m_big_en4(%rip),%r8; call msg_sized
    lea cl52_msg_bn(%rip),%rdi; lea m_big_bn1(%rip),%rsi
    lea m_space(%rip),%rdx; lea m_big_bn3(%rip),%rcx
    lea m_big_bn4(%rip),%r8; call msg_sized
    lea cl52_msg_bl(%rip),%rdi; lea m_big_bl1(%rip),%rsi
    lea m_space(%rip),%rdx; lea m_big_bl3(%rip),%rcx
    lea m_big_bl4(%rip),%r8; call msg_sized
    jmp mod_die_sized_go
mod_die_exp_msg:
    lea cl52_msg_en(%rip),%rdi; lea m_exp_en1(%rip),%rsi
    lea m_exp_en2(%rip),%rdx; lea m_big_en3(%rip),%rcx
    lea m_big_en4(%rip),%r8; call msg_sized
    lea cl52_msg_bn(%rip),%rdi; lea m_big_bn1(%rip),%rsi
    lea m_exp_bn2(%rip),%rdx; lea m_big_bn3(%rip),%rcx
    lea m_big_bn4(%rip),%r8; call msg_sized
    lea cl52_msg_bl(%rip),%rdi; lea m_big_bl1(%rip),%rsi
    lea m_exp_bl2(%rip),%rdx; lea m_big_bl3(%rip),%rcx
    lea m_big_bl4(%rip),%r8; call msg_sized
mod_die_sized_go:
    lea cl52_msg_en(%rip),%rax; mov %rax,err_en(%rip)
    lea cl52_msg_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea cl52_msg_bl(%rip),%rax; mov %rax,err_bl(%rip)
    pop %rsi; pop %rdi; jmp mod_die_go
mod_die_deep: # rdi buf rsi off
    lea m_deep_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_deep_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_deep_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp mod_die_go
mod_die_many:
    lea m_many_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_many_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_many_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp mod_die_go
mod_die_seg:
    lea m_seg_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_seg_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_seg_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp mod_die_go
mod_die_path:
    lea m_path_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_path_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_path_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp mod_die_go
# expanded-source cap from mod_copy/splice: rdi buf rsi off,
# rdx size; path = cur_file's registered path when known.
mod_die_exp:
    movq $5,mod_err_kind(%rip); mov %rdx,mod_err_size(%rip)
    movq $16000000,mod_err_limit(%rip)
    movq $0,mod_err_pathlen(%rip)
    mov cur_file(%rip),%rax; cmp $0,%rax; jl 1f; cmp $256,%rax; jae 1f
    lea file_path_tab(%rip),%rcx; mov %rax,%rdx; shl $4,%rdx
    add %rdx,%rcx; cmpq $0,8(%rcx); je 1f
    lea file_path_arena(%rip),%rax; add (%rcx),%rax
    mov %rax,mod_err_path(%rip)
    mov 8(%rcx),%rax; mov %rax,mod_err_pathlen(%rip)
1:  jmp mod_die_sized
mod_die_go:
    mov %rdi,srcbase(%rip); lea (%rdi,%rsi),%rax; mov %rax,pos(%rip); jmp diag
origin_at: # rdi ptr -> rax file id owning that source position, -1 none
    lea genbuf(%rip),%rax; cmp %rax,%rdi; jb 1f
    lea 2097152(%rax),%rax; cmp %rax,%rdi; jae 1f
    lea genbuf(%rip),%rax; sub %rax,%rdi
    mov $-1,%rax; xor %rcx,%rcx
2:  cmp gen_org_count(%rip),%rcx; jae 9f
    lea gen_org_tab(%rip),%rdx; mov %rcx,%r8; shl $4,%r8; add %r8,%rdx
    cmp %rdi,(%rdx); ja 9f
    mov 8(%rdx),%rax; inc %rcx; jmp 2b
1:  lea tr_arena(%rip),%rax; cmp %rax,%rdi; jb 3f
    lea 500000(%rax),%rax; cmp %rax,%rdi; jae 3f
    mov arena_origin(%rip),%rax; dec %rax; ret
3:  lea ppbuf(%rip),%rax; sub %rax,%rdi
    xor %rcx,%rcx
4:  cmp seg_count(%rip),%rcx; jae 8f
    lea seg_tab(%rip),%rdx; mov %rcx,%r8; imul $24,%r8; add %r8,%rdx
    cmp %rdi,(%rdx); ja 5f
    cmp %rdi,8(%rdx); jbe 5f
    mov 16(%rdx),%rax; ret
5:  inc %rcx; jmp 4b
8:  mov $-1,%rax
9:  ret
pkg_of_file: # rdi fid -> rax package id (CL53; -2 unknown)
    cmp $0,%rdi; jl 8f; cmp $256,%rdi; jae 8f
    lea file_pkg_tab(%rip),%rax; mov (%rax,%rdi,8),%rax; ret
8:  mov $-2,%rax; ret
pkg_intern_vendor: # rdi name rsi len -> rax package id >=2
    xor %rcx,%rcx
1:  cmp vendor_pkg_n(%rip),%rcx; jae 5f
    lea vendor_pkg_tab(%rip),%rdx; mov %rcx,%r8; imul $24,%r8; add %r8,%rdx
    cmp %rsi,8(%rdx); jne 4f
    xor %r9,%r9
2:  cmp %rsi,%r9; jae 3f
    lea vendor_pkg_arena(%rip),%r10; add (%rdx),%r10
    movzbq (%r10,%r9),%r11; cmp %r11b,(%rdi,%r9); jne 4f
    inc %r9; jmp 2b
3:  mov 16(%rdx),%rax; ret
4:  inc %rcx; jmp 1b
5:  cmpq $128,vendor_pkg_n(%rip); jae 8f
    mov vendor_pkg_len(%rip),%rdx; lea (%rdx,%rsi),%r8
    cmp $8192,%r8; ja 8f
    lea vendor_pkg_tab(%rip),%r9; mov vendor_pkg_n(%rip),%rcx
    imul $24,%rcx; add %rcx,%r9
    mov %rdx,(%r9); mov %rsi,8(%r9)
    mov vendor_pkg_n(%rip),%rax; add $2,%rax; mov %rax,16(%r9)
    lea vendor_pkg_arena(%rip),%r10; add %rdx,%r10
    xor %rcx,%rcx
6:  cmp %rsi,%rcx; jae 7f
    movzbq (%rdi,%rcx),%r11; mov %r11b,(%r10,%rcx); inc %rcx; jmp 6b
7:  mov %r8,vendor_pkg_len(%rip); incq vendor_pkg_n(%rip); ret
8:  mov $-2,%rax; ret
pkg_assign: # rdi fileid rsi which rdx seg rcx seglen (CL53)
    push %rbx; push %r12
    mov %rdi,%rbx
    cmp $0,%rsi; jne 1f
    mov cur_file(%rip),%rdi; call pkg_of_file; jmp 9f
1:  cmp $3,%rsi; ja 2f
    mov $1,%rax; jmp 9f
2:  xor %r8,%r8; xor %r9,%r9
3:  cmp %rcx,%r9; jae 4f
    cmpb $47,(%rdx,%r9); jne 31f; lea 1(%r9),%r8
31: inc %r9; jmp 3b
4:  lea (%rdx,%r8),%rdi; mov %rcx,%rsi; sub %r8,%rsi
    call pkg_intern_vendor
9:  lea file_pkg_tab(%rip),%rdx; mov %rax,(%rdx,%rbx,8)
    pop %r12; pop %rbx; ret
mod_register_path: # rdi fid rsi ptr rdx len
    cmp $0,%rdi; jl 9f; cmp $256,%rdi; jae 9f
    lea file_path_tab(%rip),%rax; mov %rdi,%rcx; shl $4,%rcx; add %rcx,%rax
    cmpq $0,8(%rax); jne 9f
    mov file_path_len(%rip),%rcx
    lea (%rcx,%rdx),%r8; cmp $200000,%r8; ja 9f
    mov %rcx,(%rax); mov %rdx,8(%rax); mov %r8,file_path_len(%rip)
    lea file_path_arena(%rip),%rdi; add %rcx,%rdi
    mov %rdx,%rcx; cld; rep movsb
9:  ret
mod_copy: # rdi buf rsi start rdx end -> append to expbuf (char lits
# rewritten to char_of(cp) so textual scanners stay safe)
    push %rbp; mov %rsp,%rbp; sub $80,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rdx,%rcx; sub %rsi,%rcx
    # reserve 1x segment length; char-literal rewrite growth is
    # caught per-write in mc_putc (old 2x reserve rejected ~2MiB
    # single files and under-reserved dense char literals)
    mov explen(%rip),%rax; lea (%rax,%rcx),%rax; add $64,%rax
    cmp $16000000,%rax; ja mod_copy_big
    test %rcx,%rcx; jz 99f
    cmpq $8192,seg_count(%rip); jae mod_copy_seg
    lea seg_tab(%rip),%r8; mov seg_count(%rip),%r9; imul $24,%r9; add %r9,%r8
    mov %r8,-32(%rbp)
    mov explen(%rip),%r9; mov %r9,(%r8)
    mov cur_file(%rip),%r9; mov %r9,16(%r8)
    # R9 original line/col of segment start
    lea seg_line_tab(%rip),%r8; mov seg_count(%rip),%r9; shl $4,%r9; add %r9,%r8
    movq $1,(%r8); movq $1,8(%r8)
    xor %rcx,%rcx
61: cmp -16(%rbp),%rcx; jae 69f
    mov -8(%rbp),%rax; movzbq (%rax,%rcx),%rax
    cmp $10,%rax; jne 62f
    incq (%r8); movq $1,8(%r8); jmp 63f
62: cmp $128,%rax; jb 64f; cmp $192,%rax; jb 63f
64: incq 8(%r8)
63: inc %rcx; jmp 61b
69: incq seg_count(%rip)
    mov -16(%rbp),%rax; mov %rax,-40(%rbp) # i
    movq $0,-48(%rbp) # state
1:  mov -40(%rbp),%rax; cmp -24(%rbp),%rax; jae 9f
    mov -8(%rbp),%rcx; movzbq (%rcx,%rax),%rcx
    cmpq $1,-48(%rbp); je 2f
    cmpq $2,-48(%rbp); je 3f
    cmp $34,%rcx; je 21f
    cmp $47,%rcx; je 31f
    cmp $39,%rcx; je 4f
    jmp 8f
21: movq $1,-48(%rbp); jmp 8f
2:  cmp $92,%rcx; je 22f
    cmp $34,%rcx; jne 8f; movq $0,-48(%rbp); jmp 8f
22: # copy escape pair
    call mc_putc; incq -40(%rbp)
    mov -40(%rbp),%rax; cmp -24(%rbp),%rax; jae 9f
    mov -8(%rbp),%rcx; movzbq (%rcx,%rax),%rcx
    jmp 8f
31: mov -40(%rbp),%rax; inc %rax; cmp -24(%rbp),%rax; jae 32f
    mov -8(%rbp),%rcx; cmpb $47,(%rcx,%rax); jne 32f
    movq $2,-48(%rbp)
32: mov -40(%rbp),%rax; mov -8(%rbp),%rcx; movzbq (%rcx,%rax),%rcx
    jmp 8f
3:  cmp $10,%rcx; jne 8f; movq $0,-48(%rbp); jmp 8f
4:  mov -8(%rbp),%rdi; add -40(%rbp),%rdi
    mov -8(%rbp),%rsi; add -24(%rbp),%rsi
    call lang_scan_char; cmp $0,%rax; jge 40f
    mov -40(%rbp),%rax; mov -8(%rbp),%rcx; movzbq (%rcx,%rax),%rcx
    jmp 8f
40:
    mov %rax,-56(%rbp); mov %rdx,-64(%rbp)
    lea s46s_char_of(%rip),%rbx
41: movzbq (%rbx),%rcx; test %rcx,%rcx; jz 42f
    push %rbx; call mc_putc; pop %rbx; inc %rbx; jmp 41b
42: mov -56(%rbp),%rax; xor %r12,%r12
    test %rax,%rax; jnz 43f; push $48; inc %r12; jmp 45f
43: test %rax,%rax; jz 45f
    xor %rdx,%rdx; mov $10,%rcx; div %rcx
    add $48,%rdx; push %rdx; inc %r12; jmp 43b
45: test %r12,%r12; jz 46f
    pop %rcx; push %r12; call mc_putc; pop %r12; dec %r12; jmp 45b
46: mov $41,%rcx; call mc_putc
    mov -64(%rbp),%rax; add %rax,-40(%rbp); jmp 1b
8:  call mc_putc; incq -40(%rbp); jmp 1b
9:  mov -32(%rbp),%rax; mov explen(%rip),%rcx; mov %rcx,8(%rax)
99: pop %r12; pop %rbx; leave; ret
mc_putc: # rcx byte -> expbuf[explen++], bounded
    cmpq $15999900,explen(%rip); jae mc_putc_big
    lea expbuf(%rip),%rax; add explen(%rip),%rax
    mov %cl,(%rax); incq explen(%rip); ret
mc_putc_big:
    lea expbuf(%rip),%rdi; mov explen(%rip),%rsi; mov %rsi,%rdx
    jmp mod_die_exp
mod_copy_big: # rax = explen+segment+64, frame slots live
    lea -64(%rax),%rdx; mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    jmp mod_die_exp
mod_copy_seg:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; jmp mod_die_seg
mod_putn: # rdi dst rsi n rdx src rcx len -> rax n+len or -1 (cap 4000)
    cmp $0,%rsi; jl 9f
    lea (%rsi,%rcx),%rax; cmp $4000,%rax; ja 9f
    push %rax; lea (%rdi,%rsi),%rdi; mov %rdx,%rsi; cld; rep movsb; pop %rax; ret
9:  mov $-1,%rax; ret
mod_puts: # rdi dst rsi n rdx cstr -> rax
    xor %rcx,%rcx
1:  cmpb $0,(%rdx,%rcx); je mod_putn; inc %rcx; jmp 1b
mod_skip: # rdi buf rsi len rdx i -> rax i past ws/comments
    mov %rdx,%rax
1:  cmp %rsi,%rax; jae 9f; movzbq (%rdi,%rax),%rcx
    cmp $32,%rcx; je 8f; cmp $9,%rcx; je 8f; cmp $10,%rcx; je 8f; cmp $13,%rcx; je 8f
    cmp $47,%rcx; jne 9f
    lea 1(%rax),%r8; cmp %rsi,%r8; jae 9f
    cmpb $47,(%rdi,%r8); je 2f; cmpb $42,(%rdi,%r8); jne 9f
    add $2,%rax
3:  lea 1(%rax),%r8; cmp %rsi,%r8; jae 9f
    cmpb $42,(%rdi,%rax); jne 4f; cmpb $47,(%rdi,%r8); je 5f
4:  inc %rax; jmp 3b
5:  add $2,%rax; jmp 1b
2:  cmp %rsi,%rax; jae 9f; cmpb $10,(%rdi,%rax); je 1b; inc %rax; jmp 2b
8:  inc %rax; jmp 1b
9:  ret
mod_expand_main:
    mov inpath(%rip),%rdi; mov $4,%rax; lea statbuf(%rip),%rsi; xor %rdx,%rdx; syscall
    test %rax,%rax; jnz 1f
    lea statbuf(%rip),%rax; mov (%rax),%rcx; lea dedup_pairs(%rip),%rdx; mov %rcx,(%rdx)
    mov 8(%rax),%rcx; mov %rcx,8(%rdx); movq $1,dedup_count(%rip)
1:  mov inpath(%rip),%rax; xor %rcx,%rcx; xor %r9,%r9
2:  cmpb $0,(%rax,%rcx); je 3f
    cmpb $47,(%rax,%rcx); jne 21f; lea 1(%rcx),%r9
21: inc %rcx; jmp 2b
3:  push %r9; push %rcx
    xor %rdi,%rdi; mov inpath(%rip),%rsi; mov %rcx,%rdx
    call mod_register_path
    pop %rcx; pop %r9
    lea srcbuf(%rip),%rdi; mov srclen(%rip),%rsi; mov inpath(%rip),%rdx
    mov %r9,%rcx; xor %r8,%r8; xor %r9,%r9; call mod_expand
    call pp_run
    lea ppbuf(%rip),%rax; mov %rax,srcbase(%rip); mov %rax,pos(%rip)
    add explen(%rip),%rax; mov %rax,endp(%rip); ret
mod_expand: # rdi buf rsi len rdx dir rcx dirlen r8 depth r9 fileid
    push %rbp; mov %rsp,%rbp; sub $192,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    mov cur_file(%rip),%rax; mov %rax,-104(%rbp); mov %r9,cur_file(%rip)
    movq $0,-48(%rbp); movq $0,-56(%rbp); movq $0,-64(%rbp)
    cmp $16,%r8; jbe mod_exp_loop
    mov -8(%rbp),%rdi; xor %rsi,%rsi; call mod_die_deep
mod_exp_loop:
    mov -48(%rbp),%rax; cmp -16(%rbp),%rax; jae mod_exp_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $34,%rcx; je mod_exp_string
    cmp $47,%rcx; je mod_exp_comment
    cmp $123,%rcx; je mod_exp_open
    cmp $125,%rcx; je mod_exp_close
    mov %cl,%r8b; call isident; jc mod_exp_ident
    incq -48(%rbp); jmp mod_exp_loop
mod_exp_string:
    incq -48(%rbp)
1:  mov -48(%rbp),%rax; cmp -16(%rbp),%rax; jae mod_exp_loop
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx; incq -48(%rbp)
    cmp $92,%rcx; jne 2f; incq -48(%rbp); jmp 1b
2:  cmp $34,%rcx; jne 1b; jmp mod_exp_loop
mod_exp_comment:
    mov -48(%rbp),%rax; lea 1(%rax),%rcx; cmp -16(%rbp),%rcx; jae mod_exp_next
    mov -8(%rbp),%rdi; cmpb $47,(%rdi,%rcx); jne mod_exp_next
1:  mov -48(%rbp),%rax; cmp -16(%rbp),%rax; jae mod_exp_loop
    mov -8(%rbp),%rdi; cmpb $10,(%rdi,%rax); je mod_exp_loop
    incq -48(%rbp); jmp 1b
mod_exp_open:
    incq -64(%rbp); jmp mod_exp_next
mod_exp_close:
    decq -64(%rbp)
mod_exp_next:
    incq -48(%rbp); jmp mod_exp_loop
mod_exp_ident:
    mov -48(%rbp),%rax; mov %rax,-72(%rbp)
1:  mov -48(%rbp),%rax; cmp -16(%rbp),%rax; jae 2f
    mov -8(%rbp),%rdi; mov (%rdi,%rax),%r8b; call isident; jnc 2f
    incq -48(%rbp); jmp 1b
2:  cmpq $0,-64(%rbp); jne mod_exp_loop
    mov -8(%rbp),%rax; add -72(%rbp),%rax
    mov -48(%rbp),%rdx; sub -72(%rbp),%rdx; call kwid
    cmp $35,%rax; je mod_exp_directive
    cmp $36,%rax; je mod_exp_directive
    jmp mod_exp_loop
mod_exp_directive:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -72(%rbp),%rdx; call mod_copy
    mov -40(%rbp),%rax; shl $13,%rax; lea pathbufs(%rip),%rcx; add %rcx,%rax
    mov %rax,-88(%rbp); movq $0,-80(%rbp)
    movq $0,-112(%rbp); movq $0,-152(%rbp)
mod_exp_seg:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx; call mod_skip
    mov %rax,-48(%rbp); mov %rax,-96(%rbp)
    cmpq $0,-112(%rbp); je mod_exp_seg_scan
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -96(%rbp),%rdx
    call pp_ident_end; mov %rax,-160(%rbp)
    mov -8(%rbp),%rdi; mov -96(%rbp),%rsi
    mov -160(%rbp),%rdx; sub -96(%rbp),%rdx; PPKW3 as
    test %rax,%rax; jz mod_exp_seg_scan
    mov -160(%rbp),%rax; mov %rax,-48(%rbp); jmp mod_exp_alias
mod_exp_seg_scan:
1:  mov -48(%rbp),%rax; cmp -16(%rbp),%rax; jae 2f
    mov -8(%rbp),%rdi; mov (%rdi,%rax),%r8b; call isident; jnc 2f
    incq -48(%rbp); jmp 1b
2:  mov -48(%rbp),%rax; cmp -96(%rbp),%rax; je mod_exp_synerr
    mov -8(%rbp),%rdi; add -96(%rbp),%rdi; movzbq (%rdi),%rcx
    cmp $48,%rcx; jb 3f; cmp $57,%rcx; jbe mod_exp_synerr
3:  mov -8(%rbp),%rax; add -96(%rbp),%rax
    mov -48(%rbp),%rdx; sub -96(%rbp),%rdx; call kwid
    cmp $35,%rax; je mod_exp_synerr; cmp $36,%rax; je mod_exp_synerr
    cmpq $0,-80(%rbp); je 4f
    mov -88(%rbp),%rdi; mov -80(%rbp),%rsi; lea s_slash(%rip),%rdx; call mod_puts
    mov %rax,-80(%rbp)
4:  mov -88(%rbp),%rdi; mov -80(%rbp),%rsi
    mov -8(%rbp),%rdx; add -96(%rbp),%rdx
    mov -48(%rbp),%rcx; sub -96(%rbp),%rcx; call mod_putn
    mov %rax,-80(%rbp); cmp $0,%rax; jl mod_exp_patherr
    incq -112(%rbp)
    mov -96(%rbp),%rax; mov %rax,-120(%rbp)
    mov -48(%rbp),%rax; sub -96(%rbp),%rax; mov %rax,-128(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx; call mod_skip
    mov %rax,-48(%rbp); cmp -16(%rbp),%rax; jae mod_exp_synerr
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $59,%rcx; je mod_exp_splice
    cmp $58,%rcx; jne mod_exp_maybe_as
    lea 1(%rax),%rcx; cmp -16(%rbp),%rcx; jae mod_exp_synerr
    cmpb $58,(%rdi,%rcx); jne mod_exp_synerr
    addq $2,-48(%rbp); jmp mod_exp_seg
mod_exp_maybe_as:
    mov -48(%rbp),%rax; mov %rax,-96(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -96(%rbp),%rdx
    call pp_ident_end; mov %rax,-160(%rbp)
    mov -8(%rbp),%rdi; mov -96(%rbp),%rsi
    mov -160(%rbp),%rdx; sub -96(%rbp),%rdx; PPKW3 as
    test %rax,%rax; jz mod_exp_synerr
    mov -160(%rbp),%rax; mov %rax,-48(%rbp)
mod_exp_alias:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx; call mod_skip
    mov %rax,-48(%rbp); mov %rax,-136(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -136(%rbp),%rdx
    call pp_ident_end; mov %rax,-144(%rbp)
    cmp -136(%rbp),%rax; je mod_exp_synerr
    mov -8(%rbp),%rdi; mov -136(%rbp),%rsi
    mov -144(%rbp),%rdx; sub -136(%rbp),%rdx; call pp_is_any_kw
    test %rax,%rax; jnz mod_exp_alias_die
    movq $1,-152(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -144(%rbp),%rdx; call mod_skip
    mov %rax,-48(%rbp); cmp -16(%rbp),%rax; jae mod_exp_synerr
    mov -8(%rbp),%rdi; cmpb $59,(%rdi,%rax); jne mod_exp_synerr
    jmp mod_exp_splice
mod_exp_alias_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -136(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $18,%rdi; call pp_die
mod_exp_splice:
    incq -48(%rbp)
    mov -8(%rbp),%rax; mov %rax,sp_buf(%rip)
    mov -72(%rbp),%rax; mov %rax,sp_off(%rip)
    mov -24(%rbp),%rax; mov %rax,sp_dir(%rip)
    mov -32(%rbp),%rax; mov %rax,sp_dirlen(%rip)
    cmpq $0,-152(%rbp); je mod_exp_splice_plain
    movq $1,pp_try(%rip)
    mov -80(%rbp),%rdi; mov -40(%rbp),%rsi; call mod_splice
    movq $0,pp_try(%rip)
    cmp $0,%rax; jl mod_exp_alias_item
    xor %r8,%r8; call mod_exp_register_alias
    jmp mod_exp_splice_nl
mod_exp_alias_item:
    cmpq $2,-112(%rbp); jb mod_exp_alias_bare
    mov -80(%rbp),%rdi; sub -128(%rbp),%rdi; dec %rdi
    mov -40(%rbp),%rsi; call mod_splice
    mov $1,%r8; call mod_exp_register_alias
    jmp mod_exp_splice_nl
mod_exp_alias_bare:
    mov $1,%r8; call mod_exp_register_alias
    mov -48(%rbp),%rax; mov %rax,-56(%rbp); jmp mod_exp_loop
mod_exp_register_alias: # r8 kind; caller frame slots
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -136(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov -8(%rbp),%rax; mov %rax,pp_reg_tbuf(%rip)
    mov -120(%rbp),%rax; mov %rax,pp_reg_toff(%rip)
    mov -128(%rbp),%rax; mov %rax,pp_reg_tlen(%rip)
    mov cur_file(%rip),%rdi; mov -8(%rbp),%rsi; mov -136(%rbp),%rdx
    mov -144(%rbp),%rcx; sub -136(%rbp),%rcx
    jmp pp_register_rename
mod_exp_splice_plain:
    mov -80(%rbp),%rdi; mov -40(%rbp),%rsi; call mod_splice
mod_exp_splice_nl:
    cmpq $16000000,explen(%rip); jae mod_exp_bigerr
    lea expbuf(%rip),%rax; add explen(%rip),%rax; movb $10,(%rax); incq explen(%rip)
    mov -48(%rbp),%rax; mov %rax,-56(%rbp); jmp mod_exp_loop
mod_exp_synerr:
    mov -8(%rbp),%rdi; mov -72(%rbp),%rsi; call mod_die_syntax
mod_exp_bigerr:
    mov -8(%rbp),%rdi; mov -72(%rbp),%rsi; mov explen(%rip),%rdx
    call mod_die_exp
mod_exp_patherr:
    mov -8(%rbp),%rdi; mov -72(%rbp),%rsi; call mod_die_path
mod_exp_done:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -16(%rbp),%rdx; call mod_copy
    mov -104(%rbp),%rax; mov %rax,cur_file(%rip)
    leave; ret
mod_splice: # rdi seglen rsi depth -> rax 1 spliced / 0 already seen
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); movq $0,-24(%rbp)
    mov %rsi,%rax; shl $13,%rax; lea pathbufs(%rip),%rcx; add %rcx,%rax
    mov %rax,-80(%rbp); lea 4096(%rax),%rax; mov %rax,-72(%rbp)
mod_spl_loop:
    cmpq $10,-24(%rbp); jae mod_spl_notfound
    movq $0,-32(%rbp)
    cmpq $0,-24(%rbp); je mod_spl_dir
    cmpq $1,-24(%rbp); je mod_spl_dirstd
    cmpq $2,-24(%rbp); je mod_spl_std
    cmpq $3,-24(%rbp); je mod_spl_dotdot
    cmpq $6,-24(%rbp); je mod_spl_vendor
    cmpq $7,-24(%rbp); je mod_spl_vendor
    cmpq $8,-24(%rbp); jae mod_spl_dotdot_vendor
    # which 4,5: <dir>vendor/
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; mov sp_dir(%rip),%rdx
    mov sp_dirlen(%rip),%rcx; call mod_putn; mov %rax,-32(%rbp)
mod_spl_vendor:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_vendor_slash(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp); jmp mod_spl_tail
mod_spl_dotdot_vendor:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; mov sp_dir(%rip),%rdx
    mov sp_dirlen(%rip),%rcx; call mod_putn; mov %rax,-32(%rbp)
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_dotdot_vendor(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp); jmp mod_spl_tail
mod_spl_dotdot:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; mov sp_dir(%rip),%rdx
    mov sp_dirlen(%rip),%rcx; call mod_putn; mov %rax,-32(%rbp)
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_dotdot_std(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp); jmp mod_spl_tail
mod_spl_dir:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; mov sp_dir(%rip),%rdx
    mov sp_dirlen(%rip),%rcx; call mod_putn; mov %rax,-32(%rbp); jmp mod_spl_tail
mod_spl_dirstd:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; mov sp_dir(%rip),%rdx
    mov sp_dirlen(%rip),%rcx; call mod_putn; mov %rax,-32(%rbp)
mod_spl_std:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_std_slash(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp)
mod_spl_tail:
    mov -80(%rbp),%rdx; mov -8(%rbp),%rcx
    cmpq $0,-24(%rbp); je 1f
    xor %r8,%r8; xor %r9,%r9
2:  cmp -8(%rbp),%r9; jae 3f
    cmpb $47,(%rdx,%r9); jne 21f; lea 1(%r9),%r8
21: inc %r9; jmp 2b
3:  add %r8,%rdx; sub %r8,%rcx
1:  mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; call mod_putn; mov %rax,-32(%rbp)
    cmpq $4,-24(%rbp); jb mod_spl_sfx_prr
    cmpq $5,-24(%rbp); je mod_spl_sfx_lib
    cmpq $7,-24(%rbp); je mod_spl_sfx_lib
    cmpq $9,-24(%rbp); je mod_spl_sfx_lib
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_src_lib(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp); jmp mod_spl_sfx_done
mod_spl_sfx_lib:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_lib(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp); jmp mod_spl_sfx_done
mod_spl_sfx_prr:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_dot_prr(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp)
mod_spl_sfx_done:
    cmp $0,%rax; jl mod_spl_next
    mov -72(%rbp),%rdi; movb $0,(%rdi,%rax)
    mov $2,%rax; xor %rsi,%rsi; xor %rdx,%rdx; syscall
    test %rax,%rax; js mod_spl_next
    mov %rax,-40(%rbp)
    mov $5,%rax; mov -40(%rbp),%rdi; lea statbuf(%rip),%rsi; xor %rdx,%rdx; syscall
    lea statbuf(%rip),%rax; mov 24(%rax),%eax; and $61440,%eax; cmp $32768,%eax
    jne mod_spl_close_next
    lea statbuf(%rip),%rax; mov (%rax),%rcx; mov %rcx,-48(%rbp)
    mov 8(%rax),%rcx; mov %rcx,-56(%rbp)
    xor %rcx,%rcx
1:  cmp dedup_count(%rip),%rcx; jae 2f
    lea dedup_pairs(%rip),%rax; mov %rcx,%rdx; shl $4,%rdx; add %rdx,%rax
    mov -48(%rbp),%rdx; cmp %rdx,(%rax); jne 11f
    mov -56(%rbp),%rdx; cmp %rdx,8(%rax); je mod_spl_seen
11: inc %rcx; jmp 1b
2:  cmpq $256,dedup_count(%rip); jae mod_spl_many
    lea statbuf(%rip),%rax; cmpq $8000000,48(%rax); ja mod_spl_bigerr
    lea dedup_pairs(%rip),%rax; mov dedup_count(%rip),%rcx; shl $4,%rcx; add %rcx,%rax
    mov -48(%rbp),%rcx; mov %rcx,(%rax)
    mov -56(%rbp),%rcx; mov %rcx,8(%rax)
    mov dedup_count(%rip),%rcx; mov %rcx,-88(%rbp); incq dedup_count(%rip)
    mov -88(%rbp),%rdi; mov -72(%rbp),%rsi; mov -32(%rbp),%rdx
    call mod_register_path
    mov -88(%rbp),%rdi; mov -24(%rbp),%rsi
    mov -80(%rbp),%rdx; mov -8(%rbp),%rcx; call pkg_assign
    movq $0,-64(%rbp)
mod_spl_read:
    cmpq $8000000,-64(%rbp); jae mod_spl_probe
    mov -16(%rbp),%rax; imul $8000000,%rax; lea modbufs(%rip),%rsi; add %rax,%rsi
    add -64(%rbp),%rsi; mov $8000000,%rdx; sub -64(%rbp),%rdx
    xor %rax,%rax; mov -40(%rbp),%rdi; syscall
    test %rax,%rax; js mod_spl_notfound2; jz mod_spl_read_done
    add %rax,-64(%rbp); jmp mod_spl_read
mod_spl_read_done:
    mov $3,%rax; mov -40(%rbp),%rdi; syscall
    xor %rcx,%rcx; xor %rdx,%rdx
1:  cmp -32(%rbp),%rcx; jae 2f
    mov -72(%rbp),%rax; cmpb $47,(%rax,%rcx); jne 11f; lea 1(%rcx),%rdx
11: inc %rcx; jmp 1b
2:  mov -16(%rbp),%rax; imul $8000000,%rax; lea modbufs(%rip),%rdi; add %rax,%rdi
    mov -64(%rbp),%rsi; mov -72(%rbp),%r8; mov %rdx,%rcx; mov %r8,%rdx
    mov -16(%rbp),%r8; inc %r8; mov -88(%rbp),%r9; call mod_expand
    mov $1,%rax; leave; ret
mod_spl_seen:
    mov $3,%rax; mov -40(%rbp),%rdi; syscall
    xor %eax,%eax; leave; ret
mod_spl_close_next:
    mov $3,%rax; mov -40(%rbp),%rdi; syscall
mod_spl_next:
    incq -24(%rbp); jmp mod_spl_loop
mod_spl_notfound2:
    mov $3,%rax; mov -40(%rbp),%rdi; syscall
mod_spl_notfound:
    cmpq $0,pp_try(%rip); je 1f
    mov $-1,%rax; leave; ret
1:  mov sp_buf(%rip),%rdi; mov sp_off(%rip),%rsi; call mod_die_notfound
mod_spl_many:
    mov sp_buf(%rip),%rdi; mov sp_off(%rip),%rsi; call mod_die_many
mod_spl_probe: # at cap: one more byte means the file grew past it
    xor %rax,%rax; mov -40(%rbp),%rdi; lea mod_probe(%rip),%rsi
    mov $1,%rdx; syscall
    test %rax,%rax; jg mod_spl_grew
    jmp mod_spl_read_done
mod_spl_grew:
    add %rax,-64(%rbp)
mod_spl_bigerr: # sized: cand path in frame, size from stat or read
    movq $2,mod_err_kind(%rip); movq $8000000,mod_err_limit(%rip)
    mov -72(%rbp),%rax; mov %rax,mod_err_path(%rip)
    mov -32(%rbp),%rax; mov %rax,mod_err_pathlen(%rip)
    lea statbuf(%rip),%rax; mov 48(%rax),%rax
    cmp -64(%rbp),%rax; jae 1f; mov -64(%rbp),%rax
1:  mov %rax,mod_err_size(%rip)
    mov sp_buf(%rip),%rdi; mov sp_off(%rip),%rsi; call mod_die_sized

