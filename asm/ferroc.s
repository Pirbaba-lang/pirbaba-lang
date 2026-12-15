# =====================================================================
# ferroc.s -- the Ferrum compiler, written in hand-written x86-64 asm.
#
# No libc, syscalls only.  This one assembly file assembles (as + ld)
# into a standalone compiler binary that reads a .f file and writes a
# .s file:  ferroc input.f output.s
#
# Pipeline inside this file (stages fused where asm makes fusion
# cheaper -- the parser emits code as it goes, single pass):
#   1. advance()      the LEXER   -- characters -> one "current token"
#   2. parse_*()      the PARSER  -- recursive descent, one function
#                                    per grammar rule (grammar below)
#   3. (type checker) values are all i64 by construction in v1; the
#                     undefined-variable check lives in lookup_var().
#                     Full type/borrow checking is still TODO.
#   4. emit helpers   CODEGEN     -- the parser appends x86-64 asm text
#                                    to out_buf *as it parses*
#                                    ("single pass": no AST is built)
#
# CONVENTIONS used throughout this file (read this first!):
#   * Intel syntax (.intel_syntax noprefix): `mov dst, src`.
#   * All parser/lexer STATE lives in memory globals (tok_kind,
#     src_pos, depth, ...).  After any `call`, reload what you need
#     from memory -- helper functions may clobber caller-saved regs.
#   * A local value that must survive a recursive `call` is pushed on
#     the machine stack before the call and popped after.
#   * Functions take args in rdi, rsi, ... and return in rax.
#     rbx / r12-r15 are callee-saved: push them if you use them.
#   * Syscalls clobber rcx and r11 only.
#   * `depth` counts scratch `push rax`es in the *emitted* program
#     (not this compiler's own stack).  It drives 16-byte alignment
#     padding around emitted `call`s.
#
# Limits of v1 (deliberate, documented in README-ASM.md):
#   * fixed 256-byte stack frame per function, max 32 vars per fn
#   * max 6 args, identifiers up to 63 chars, source up to 64 KiB
#   * i64 only; no if/while yet (keywords lex, parser rejects them)
# =====================================================================

    .intel_syntax noprefix

# Token kinds: 0=EOF, 256=INT, 257=IDENT, 258=KEYWORD, 259=ARROW,
# otherwise the ASCII code of the symbol itself ('+', '(', ...).

    .text
    .global _start

# ---------------------------------------------------------------------
# _start: ferroc <input.f> <output.s>
#   stack at entry: [rsp]=argc, [rsp+8]=argv[0], [rsp+16]=argv[1], ...
# ---------------------------------------------------------------------
_start:
    mov rax, [rsp]
    cmp rax, 3
    jb .Lstart_usage                # need argv[1] and argv[2]
    mov rax, [rsp+16]
    mov [in_path], rax
    mov rax, [rsp+24]
    mov [out_path], rax

    # open(input, O_RDONLY=0, 0)                       SYS_open = 2
    mov rdi, [in_path]
    xor esi, esi
    xor edx, edx
    mov eax, 2
    syscall
    test rax, rax
    js .Lstart_open_fail
    mov [in_fd], rax

    # read the whole file into src_buf                 SYS_read = 0
.Lstart_read_loop:
    mov rax, [src_len]
    cmp rax, 65536
    jae .Lstart_src_big
    mov rdi, [in_fd]
    lea rsi, [src_buf]
    add rsi, rax                # cursor = src_buf + src_len
    mov rdx, 65536
    sub rdx, rax                # remaining space
    xor eax, eax                # SYS_read
    syscall
    test rax, rax
    js .Lstart_read_fail
    jz .Lstart_read_done        # 0 bytes = EOF
    add [src_len], rax
    jmp .Lstart_read_loop
.Lstart_read_done:

    call parse_program          # <== the compiler lives here

    # open(output, O_WRONLY|O_CREAT|O_TRUNC=577, 0644=420)
    mov rdi, [out_path]
    mov esi, 577
    mov edx, 420
    mov eax, 2
    syscall
    test rax, rax
    js .Lstart_out_fail
    mov [out_fd], rax

    # write(out_buf, out_len)                          SYS_write = 1
    lea rbx, [out_buf]          # cursor (syscalls preserve rbx/r12)
    mov r12, [out_len]          # remaining bytes
.Lstart_write_loop:
    test r12, r12
    jz .Lstart_write_done
    mov rdi, [out_fd]
    mov rsi, rbx
    mov rdx, r12
    mov eax, 1
    syscall
    test rax, rax
    jle .Lstart_write_fail
    add rbx, rax
    sub r12, rax
    jmp .Lstart_write_loop
.Lstart_write_done:
    mov eax, 60                 # SYS_exit
    xor edi, edi
    syscall

.Lstart_usage:    lea rdi, [msg_usage];    call fail2
.Lstart_open_fail: lea rdi, [msg_open_in]; call fail
.Lstart_read_fail: lea rdi, [msg_read];    call fail
.Lstart_src_big:  lea rdi, [msg_src_big];  call fail
.Lstart_out_fail: lea rdi, [msg_open_out]; call fail
.Lstart_write_fail: lea rdi, [msg_write];  call fail

# ---------------------------------------------------------------------
# fail(rdi=msg): print msg to stderr, exit 1.   fail2: exit 2.
# Never returns.
# ---------------------------------------------------------------------
fail:
    mov r8, rdi                 # r8 survives the write syscall
    xor ecx, ecx                # strlen
.Lfail_len:
    movzx eax, byte ptr [r8+rcx]
    test al, al
    jz .Lfail_write
    inc rcx
    jmp .Lfail_len
.Lfail_write:
    mov edi, 2                  # stderr
    mov rsi, r8
    mov rdx, rcx
    mov eax, 1
    syscall
    mov edi, 1
    mov eax, 60
    syscall

fail2:
    mov r8, rdi
    xor ecx, ecx
.Lfail2_len:
    movzx eax, byte ptr [r8+rcx]
    test al, al
    jz .Lfail2_write
    inc rcx
    jmp .Lfail2_len
.Lfail2_write:
    mov edi, 2
    mov rsi, r8
    mov rdx, rcx
    mov eax, 1
    syscall
    mov edi, 2                  # exit code 2 = usage error
    mov eax, 60
    syscall

# ---------------------------------------------------------------------
# out_ch(rdi = char): append one byte to the output buffer.
# ---------------------------------------------------------------------
out_ch:
    mov rax, [out_len]
    cmp rax, 131072
    jae .Loutch_big
    lea rcx, [out_buf]
    mov byte ptr [rcx+rax], dil
    inc rax
    mov [out_len], rax
    ret
.Loutch_big:
    lea rdi, [msg_out_big]
    jmp fail

# ---------------------------------------------------------------------
# out_s(rdi = NUL-terminated string): append a string to out_buf.
# ---------------------------------------------------------------------
out_s:
    push rbx                    # callee-saved: holds the cursor
    mov rbx, rdi
.Louts_loop:
    movzx eax, byte ptr [rbx]
    test al, al
    jz .Louts_done
    mov rdi, rax                # out_ch preserves rbx
    call out_ch
    inc rbx
    jmp .Louts_loop
.Louts_done:
    pop rbx
    ret

# ---------------------------------------------------------------------
# out_int(rdi = unsigned value): append its decimal text.
# (Only non-negative values are ever printed: literals and offsets.)
# ---------------------------------------------------------------------
out_int:
    push rbx
    push r12
    sub rsp, 32
    lea rbx, [rsp+32]           # one past the last digit slot
    xor r12d, r12d              # digit count
    mov rax, rdi
    mov rcx, 10
.Loi_digit:
    xor edx, edx
    div rcx                     # rax = quotient, rdx = remainder
    add edx, 48                 # remainder -> ASCII digit
    dec rbx
    mov byte ptr [rbx], dl
    inc r12
    test rax, rax
    jnz .Loi_digit
.Loi_emit:
    test r12, r12
    jz .Loi_done
    movzx edi, byte ptr [rbx]   # out_ch preserves rbx/r12
    call out_ch
    inc rbx
    dec r12
    jmp .Loi_emit
.Loi_done:
    add rsp, 32
    pop r12
    pop rbx
    ret

# ---------------------------------------------------------------------
# str_eq(rdi=a, rsi=b) -> rax = 1 if equal strings else 0
# ---------------------------------------------------------------------
str_eq:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
.Lseq_loop:
    movzx eax, byte ptr [rbx]
    movzx ecx, byte ptr [r12]
    cmp al, cl
    jne .Lseq_ne
    test al, al                 # equal NULs = equal strings
    jz .Lseq_eq
    inc rbx
    inc r12
    jmp .Lseq_loop
.Lseq_ne:
    xor eax, eax
    jmp .Lseq_done
.Lseq_eq:
    mov eax, 1
.Lseq_done:
    pop r12
    pop rbx
    ret

# ---------------------------------------------------------------------
# copy_name(rdi=dst, rsi=src): copy a NUL-terminated name (dst is 64B).
# ---------------------------------------------------------------------
copy_name:
.Lcn_loop:
    movzx eax, byte ptr [rsi]
    mov byte ptr [rdi], al
    inc rdi
    inc rsi
    test al, al
    jnz .Lcn_loop
    ret

# ---------------------------------------------------------------------
# is_ident_start(rdi=char) -> rax = 1/0   ('_', a-z, A-Z)
# is_ident_char (rdi=char) -> rax = 1/0   (the above, plus 0-9)
# ---------------------------------------------------------------------
is_ident_start:
    mov eax, edi
    cmp al, '_'
    je .Lis_yes
    cmp al, 'a'
    jb .Lis_no
    cmp al, 'z'
    jbe .Lis_yes
    cmp al, 'A'
    jb .Lis_no
    cmp al, 'Z'
    jbe .Lis_yes
.Lis_no:
    xor eax, eax
    ret
.Lis_yes:
    mov eax, 1
    ret

is_ident_char:
    mov ecx, edi                # keep the char in rcx across the call
    call is_ident_start
    test eax, eax
    jnz .Lic_yes
    mov eax, ecx
    cmp al, '0'
    jb .Lic_no
    cmp al, '9'
    jbe .Lic_yes
.Lic_no:
    xor eax, eax
    ret
.Lic_yes:
    mov eax, 1
    ret

# =====================================================================
# STAGE 1: THE LEXER -- advance() loads the next token into globals:
#   tok_kind (0 EOF / 256 INT / 257 IDENT / 258 KW / 259 ARROW / ASCII)
#   tok_val  (the integer for INT, the char code for symbols)
#   tok_name (the text for IDENT / KEYWORD)
# =====================================================================
advance:
    push rbx                    # rbx = scratch index (word length / value)
    push r12                    # r12 = keyword-table index

    # ---- skip whitespace and // comments ----
.Ladv_skip:
    mov rax, [src_pos]
    cmp rax, [src_len]
    jae .Ladv_eof
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    cmp al, ' '
    je .Ladv_ws
    cmp al, 9                   # tab
    je .Ladv_ws
    cmp al, 10                  # newline
    je .Ladv_ws
    cmp al, 13                  # carriage return
    je .Ladv_ws
    cmp al, '/'
    jne .Ladv_char
    mov rdi, [src_pos]          # '/' -- comment only if next char is '/'
    inc rdi
    cmp rdi, [src_len]
    jae .Ladv_char
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rdi]
    cmp al, '/'
    jne .Ladv_char
    add qword ptr [src_pos], 2
.Ladv_comment:
    mov rax, [src_pos]
    cmp rax, [src_len]
    jae .Ladv_skip
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    cmp al, 10
    je .Ladv_skip
    inc qword ptr [src_pos]
    jmp .Ladv_comment
.Ladv_ws:
    inc qword ptr [src_pos]
    jmp .Ladv_skip

    # ---- one real token ----
.Ladv_char:
    mov rax, [src_pos]
    cmp rax, [src_len]
    jae .Ladv_eof
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    mov r8d, eax                # r8 = the char (helpers preserve r8)
    mov edi, eax
    call is_ident_start
    test eax, eax
    jnz .Ladv_word
    mov eax, r8d
    cmp al, '0'
    jb .Ladv_sym_or_arrow
    cmp al, '9'
    ja .Ladv_sym_or_arrow
    jmp .Ladv_digit

.Ladv_sym_or_arrow:
    cmp r8b, '-'
    jne .Ladv_symbol
    mov rax, [src_pos]          # '-' '>' = ARROW?
    inc rax
    cmp rax, [src_len]
    jae .Ladv_symbol
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    cmp al, '>'
    jne .Ladv_symbol
    add qword ptr [src_pos], 2
    mov qword ptr [tok_kind], 259
    mov qword ptr [tok_val], 0
    jmp .Ladv_ret

.Ladv_symbol:
    xor ecx, ecx                # index into sym_chars
.Ladv_sym_loop:
    lea rax, [sym_chars]
    movzx eax, byte ptr [rax+rcx]
    test al, al
    jz .Ladv_bad_char
    cmp al, r8b
    je .Ladv_sym_found
    inc rcx
    jmp .Ladv_sym_loop
.Ladv_sym_found:
    mov eax, r8d
    mov [tok_kind], rax
    mov [tok_val], rax
    inc qword ptr [src_pos]
    jmp .Ladv_ret
.Ladv_bad_char:
    lea rdi, [msg_bad_char]
    call fail

.Ladv_word:
    xor ebx, ebx                # rbx = characters read so far
.Ladv_word_loop:
    mov rax, [src_pos]
    cmp rax, [src_len]
    jae .Ladv_word_done
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    mov r8d, eax
    mov edi, eax
    call is_ident_char          # preserves rbx and r8
    test eax, eax
    jz .Ladv_word_done
    lea rcx, [tok_name]
    mov byte ptr [rcx+rbx], r8b
    inc rbx
    inc qword ptr [src_pos]
    jmp .Ladv_word_loop
.Ladv_word_done:
    lea rcx, [tok_name]
    mov byte ptr [rcx+rbx], 0
    xor r12d, r12d              # keyword-table index
.Ladv_kw_loop:
    cmp r12, 9
    jae .Ladv_kw_ident
    lea rax, [kw_table]
    mov rdi, [rax+r12*8]
    lea rsi, [tok_name]
    call str_eq
    test eax, eax
    jnz .Ladv_kw_found
    inc r12
    jmp .Ladv_kw_loop
.Ladv_kw_ident:
    mov qword ptr [tok_kind], 257
    jmp .Ladv_ret
.Ladv_kw_found:
    mov qword ptr [tok_kind], 258
    jmp .Ladv_ret

.Ladv_digit:
    xor ebx, ebx                # rbx = the accumulating value
.Ladv_digit_loop:
    mov rax, [src_pos]
    cmp rax, [src_len]
    jae .Ladv_digit_done
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    cmp al, '0'
    jb .Ladv_digit_done
    cmp al, '9'
    ja .Ladv_digit_done
    sub eax, 48                 # ASCII -> numeric digit
    imul rbx, rbx, 10
    add rbx, rax
    inc qword ptr [src_pos]
    jmp .Ladv_digit_loop
.Ladv_digit_done:
    mov [tok_val], rbx
    mov qword ptr [tok_kind], 256
    jmp .Ladv_ret

.Ladv_eof:
    mov qword ptr [tok_kind], 0
.Ladv_ret:
    pop r12
    pop rbx
    ret

# ---------------------------------------------------------------------
# expect_kind(rdi=kind): fail unless the current token is that kind.
# expect_kw(rdi=name-ptr): fail unless current token is that keyword.
# ---------------------------------------------------------------------
expect_kind:
    mov rax, [tok_kind]
    cmp rax, rdi
    je .Lexpk_ok
    lea rdi, [msg_unexpected]
    jmp fail
.Lexpk_ok:
    ret

expect_kw:
    push rbx
    mov rbx, rdi
    cmp qword ptr [tok_kind], 258
    jne .Lexkw_fail
    lea rdi, [tok_name]
    mov rsi, rbx
    call str_eq
    test eax, eax
    jz .Lexkw_fail
    pop rbx
    ret
.Lexkw_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# ---------------------------------------------------------------------
# Variable slots for the function being compiled.
# var i (0-based) lives at [rbp - (i+1)*8]; offsets stored positive.
# ---------------------------------------------------------------------
register_var:                   # rdi=name -> rax = offset (8, 16, ...)
    push rbx
    mov rbx, rdi
    mov rax, [var_count]
    cmp rax, 32
    jae .Lreg_fail
    shl rax, 6                  # entry = var_names + count*64
    lea rdi, [var_names]
    add rdi, rax
    mov rsi, rbx
    call copy_name
    mov rax, [var_count]
    inc rax
    shl rax, 3                  # offset = (count+1)*8
    mov rcx, [var_count]
    lea rdx, [var_offs]
    mov [rdx+rcx*8], rax
    inc qword ptr [var_count]
    pop rbx
    ret                         # rax = offset
.Lreg_fail:
    lea rdi, [msg_too_many_vars]
    jmp fail

lookup_var:                     # rdi=name -> rax = offset, or 0 if absent
    push rbx
    push r12
    mov rbx, rdi
    xor r12d, r12d              # i
.Llv_loop:
    cmp r12, [var_count]
    jae .Llv_notfound
    mov rcx, r12
    shl rcx, 6
    lea rdi, [var_names]
    add rdi, rcx
    mov rsi, rbx
    call str_eq
    test eax, eax
    jnz .Llv_found
    inc r12
    jmp .Llv_loop
.Llv_found:
    lea rax, [var_offs]
    mov rax, [rax+r12*8]
    jmp .Llv_done
.Llv_notfound:
    xor eax, eax
.Llv_done:
    pop r12
    pop rbx
    ret

# ---------------------------------------------------------------------
# Code-emit helpers.  Each appends assembly text for one instruction.
# ---------------------------------------------------------------------
emit_mov_imm:                   # rdi = value    ->  mov rax, <value>
    push rdi
    lea rdi, [s_mov_imm]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_mov_imm_suf]    # ", %rax\n"
    call out_s
    ret

emit_mov_var:                   # rdi = offset   ->  mov rax, [rbp-<off>]
    push rdi
    lea rdi, [s_mov_var]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_rbracket_nl]
    call out_s
    ret

emit_store_rax:                 # rdi = offset   ->  mov [rbp-<off>], rax
    push rdi
    lea rdi, [s_store_pre]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_store_rax]
    call out_s
    ret

emit_store_arg:                 # rdi = offset, rsi = arg index (0..5)
    cmp rsi, 6
    jae .Luea_fail
    mov [tmp_off], rdi
    mov [tmp_idx], rsi
    lea rdi, [s_mov_pre]        # "    mov "
    call out_s
    mov rax, [tmp_idx]          # "%rdi" etc. -- reg FIRST in AT&T order
    lea rcx, [arg_regs]
    mov rdi, [rcx+rax*8]
    call out_s
    lea rdi, [s_comma_minus]    # ", -"
    call out_s
    mov rdi, [tmp_off]
    call out_int
    lea rdi, [s_store_rax]      # "(%rbp)\n"
    call out_s
    ret
.Luea_fail:
    lea rdi, [msg_too_many_args]
    jmp fail

emit_pop_reg:                   # rdi = arg index ->  pop <argreg>
    cmp rdi, 6
    jae .Luep_fail
    mov [tmp_idx], rdi
    lea rdi, [s_pop_pre]
    call out_s
    mov rax, [tmp_idx]
    lea rcx, [arg_regs]
    mov rdi, [rcx+rax*8]
    call out_s
    mov edi, 10
    call out_ch
    ret
.Luep_fail:
    lea rdi, [msg_too_many_args]
    jmp fail

# =====================================================================
# STAGES 2+4: PARSER, emitting asm as it goes (single pass).
# Grammar:
#   program    := fn_decl+
#   fn_decl    := 'fn' IDENT '(' params? ')' '->' 'i64' '{' stmt* '}'
#   stmt       := 'let' IDENT ':' 'i64' '=' expr ';'
#               | 'return' expr ';'
#   expr       := comparison            (loosest)
#   comparison := add (('<'|'>') add)*
#   add        := mul (('+'|'-') mul)*
#   mul        := unary (('*'|'/') unary)*
#   unary      := '-' unary | atom
#   atom       := INT | IDENT | IDENT '(' args? ')' | '(' expr ')'
# =====================================================================

parse_program:
    call advance
    lea rdi, [s_text]
    call out_s
.Lpp_loop:
    cmp qword ptr [tok_kind], 0
    je .Lpp_done
    call parse_fn
    jmp .Lpp_loop
.Lpp_done:
    ret

parse_fn:
    lea rdi, [s_kw_fn]
    call expect_kw
    call advance
    cmp qword ptr [tok_kind], 257
    jne .Lpf_fail
    lea rdi, [fn_name]
    lea rsi, [tok_name]
    call copy_name
    call advance                # consume name
    mov edi, '('
    call expect_kind
    call advance
    lea rdi, [s_globl]          # ".global <name>\n<name>:\n"
    call out_s
    lea rdi, [fn_name]
    call out_s
    mov edi, 10
    call out_ch
    lea rdi, [fn_name]
    call out_s
    mov edi, ':'
    call out_ch
    mov edi, 10
    call out_ch
    lea rdi, [s_prologue]       # push rbp / mov rbp,rsp / sub rsp,256
    call out_s
    mov qword ptr [var_count], 0
    mov qword ptr [depth], 0
    mov qword ptr [param_idx], 0
    cmp qword ptr [tok_kind], ')'
    je .Lpf_params_done
.Lpf_param_loop:
    cmp qword ptr [tok_kind], 257
    jne .Lpf_fail
    lea rdi, [save_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov edi, ':'
    call expect_kind
    call advance
    lea rdi, [s_i64]
    call expect_kw
    call advance
    lea rdi, [save_name]
    call register_var           # rax = this param's offset
    mov rdi, rax
    mov rsi, [param_idx]
    call emit_store_arg
    inc qword ptr [param_idx]
    cmp qword ptr [tok_kind], ','
    jne .Lpf_params_done
    call advance
    jmp .Lpf_param_loop
.Lpf_params_done:
    mov edi, ')'
    call expect_kind
    call advance
    mov edi, 259                # ARROW
    call expect_kind
    call advance
    lea rdi, [s_i64]
    call expect_kw
    call advance
    mov edi, '{'
    call expect_kind
    call advance
.Lpf_body_loop:
    cmp qword ptr [tok_kind], '}'
    je .Lpf_body_done
    call parse_stmt
    jmp .Lpf_body_loop
.Lpf_body_done:
    call advance
    lea rdi, [s_fallthrough]    # xor eax,eax / leave / ret
    call out_s
    ret
.Lpf_fail:
    lea rdi, [msg_unexpected]
    jmp fail

parse_stmt:
    cmp qword ptr [tok_kind], 258
    jne .Lps_fail
    lea rdi, [tok_name]
    lea rsi, [s_kw_let]
    call str_eq
    test eax, eax
    jnz .Lps_let
    lea rdi, [tok_name]
    lea rsi, [s_kw_return]
    call str_eq
    test eax, eax
    jnz .Lps_return
    jmp .Lps_fail
.Lps_let:
    call advance
    cmp qword ptr [tok_kind], 257
    jne .Lps_fail
    lea rdi, [let_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov edi, ':'
    call expect_kind
    call advance
    lea rdi, [s_i64]
    call expect_kw
    call advance
    mov edi, '='
    call expect_kind
    call advance
    call parse_expr
    lea rdi, [let_name]
    call register_var           # in scope only AFTER its initializer
    mov rdi, rax
    call emit_store_rax
    mov edi, ';'
    call expect_kind
    call advance
    ret
.Lps_return:
    call advance
    call parse_expr
    lea rdi, [s_leave_ret]
    call out_s
    mov edi, ';'
    call expect_kind
    call advance
    ret
.Lps_fail:
    lea rdi, [msg_unexpected]
    jmp fail

parse_expr:
    jmp parse_comparison

parse_comparison:
    call parse_add
.Lpc_loop:
    mov rax, [tok_kind]
    cmp rax, '<'
    je .Lpc_op
    cmp rax, '>'
    jne .Lpc_done
.Lpc_op:
    mov rax, [tok_val]
    push rax                    # operator must survive the right operand
    call advance
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    call parse_add
    lea rdi, [s_mov_pop]
    call out_s
    dec qword ptr [depth]
    pop rax                     # the operator, again
    cmp al, '<'
    je .Lpc_lt
    lea rdi, [s_setg]
    jmp .Lpc_emit
.Lpc_lt:
    lea rdi, [s_setl]
.Lpc_emit:
    call out_s
    jmp .Lpc_loop
.Lpc_done:
    ret

parse_add:
    call parse_mul
.Lpa_loop:
    mov rax, [tok_kind]
    cmp rax, '+'
    je .Lpa_op
    cmp rax, '-'
    jne .Lpa_done
.Lpa_op:
    mov rax, [tok_val]
    push rax
    call advance
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    call parse_mul
    lea rdi, [s_mov_pop]
    call out_s
    dec qword ptr [depth]
    pop rax
    cmp al, '+'
    je .Lpa_add
    lea rdi, [s_sub]
    jmp .Lpa_emit
.Lpa_add:
    lea rdi, [s_add]
.Lpa_emit:
    call out_s
    jmp .Lpa_loop
.Lpa_done:
    ret

parse_mul:
    call parse_unary
.Lpm_loop:
    mov rax, [tok_kind]
    cmp rax, '*'
    je .Lpm_op
    cmp rax, '/'
    jne .Lpm_done
.Lpm_op:
    mov rax, [tok_val]
    push rax
    call advance
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    call parse_unary
    lea rdi, [s_mov_pop]
    call out_s
    dec qword ptr [depth]
    pop rax
    cmp al, '*'
    je .Lpm_mul
    lea rdi, [s_div]
    jmp .Lpm_emit
.Lpm_mul:
    lea rdi, [s_imul]
.Lpm_emit:
    call out_s
    jmp .Lpm_loop
.Lpm_done:
    ret

parse_unary:
    cmp qword ptr [tok_kind], '-'
    jne .Lpun_atom
    call advance
    call parse_unary
    lea rdi, [s_neg]
    call out_s
    ret
.Lpun_atom:
    jmp parse_atom

parse_atom:
    mov rax, [tok_kind]
    cmp rax, 256                # INT
    je .Lpat_int
    cmp rax, 257                # IDENT
    je .Lpat_ident
    cmp rax, '('
    je .Lpat_paren
    jmp .Lpat_fail
.Lpat_int:
    mov rdi, [tok_val]
    call emit_mov_imm
    call advance
    ret
.Lpat_paren:
    call advance
    call parse_expr
    mov edi, ')'
    call expect_kind
    call advance
    ret
.Lpat_ident:
    lea rdi, [save_name]
    lea rsi, [tok_name]
    call copy_name
    call advance                # '(' means call; anything else: variable
    cmp qword ptr [tok_kind], '('
    jne .Lpat_var
    # ---- function call ----
    mov rax, [call_depth]       # stash the callee name in its nesting slot
    cmp rax, 64
    jae .Lpat_fail
    shl rax, 6
    lea rdi, [call_names]
    add rdi, rax
    lea rsi, [save_name]
    call copy_name
    inc qword ptr [call_depth]
    call advance                # consume '('
    push 0                      # host-stack slot: this call's arg count
    cmp qword ptr [tok_kind], ')'
    je .Lpat_args_done
.Lpat_arg_loop:
    call parse_expr
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    inc qword ptr [rsp]         # arg_count++
    cmp qword ptr [tok_kind], ','
    jne .Lpat_args_done
    call advance
    jmp .Lpat_arg_loop
.Lpat_args_done:
    mov edi, ')'
    call expect_kind
    call advance
    mov rax, [rsp]
    cmp rax, 6
    ja .Lpat_fail               # >6 args: stack args are a TODO
    mov rax, [rsp]
    dec rax
    mov [tmp_i], rax            # pop args into regs, right to left
.Lpat_pop_loop:
    cmp qword ptr [tmp_i], 0
    jl .Lpat_pops_done
    mov rdi, [tmp_i]
    call emit_pop_reg
    dec qword ptr [depth]
    dec qword ptr [tmp_i]
    jmp .Lpat_pop_loop
.Lpat_pops_done:
    mov rax, [depth]            # 16-byte alignment for the call
    and rax, 1
    jz .Lpat_nopad
    lea rdi, [s_pad_sub]
    call out_s
.Lpat_nopad:
    lea rdi, [s_call_pre]
    call out_s
    mov rax, [call_depth]       # our name slot (inner calls came & went)
    dec rax
    shl rax, 6
    lea rdi, [call_names]
    add rdi, rax
    call out_s
    mov edi, 10
    call out_ch
    mov rax, [depth]
    and rax, 1
    jz .Lpat_nopad2
    lea rdi, [s_pad_add]
    call out_s
.Lpat_nopad2:
    dec qword ptr [call_depth]
    pop rax                     # discard the arg-count slot
    ret
.Lpat_var:
    lea rdi, [save_name]
    call lookup_var
    test rax, rax
    jz .Lpat_fail
    mov rdi, rax
    call emit_mov_var
    ret
.Lpat_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# =====================================================================
# DATA
# =====================================================================
    .section .rodata
msg_usage:      .asciz "usage: ferroc <input.f> <output.s>\n"
msg_open_in:    .asciz "error: cannot open input file\n"
msg_read:       .asciz "error: cannot read input file\n"
msg_src_big:    .asciz "error: source file too large (max 65536 bytes)\n"
msg_out_big:    .asciz "error: generated assembly too large\n"
msg_open_out:   .asciz "error: cannot create output file\n"
msg_write:      .asciz "error: cannot write output file\n"
msg_bad_char:   .asciz "error: unexpected character\n"
msg_unexpected: .asciz "error: unexpected token\n"
msg_too_many_args: .asciz "error: too many arguments (max 6)\n"
msg_too_many_vars: .asciz "error: too many variables in one function (max 32)\n"

s_kw_fn:     .asciz "fn"
s_kw_let:    .asciz "let"
s_kw_return: .asciz "return"
s_kw_if:     .asciz "if"
s_kw_else:   .asciz "else"
s_i64:       .asciz "i64"
s_kw_i32:    .asciz "i32"
s_kw_u8:     .asciz "u8"
s_kw_bool:   .asciz "bool"

sym_chars:   .asciz "+-*/(){};:,=<>"

# Argument-register names in AT&T form (%rdi ...).
s_rdi: .asciz "%rdi"
s_rsi: .asciz "%rsi"
s_rdx: .asciz "%rdx"
s_rcx: .asciz "%rcx"
s_r8:  .asciz "%r8"
s_r9:  .asciz "%r9"

# Emitted-program instruction templates.  NOTE: the *output* of this
# compiler is AT&T-syntax asm (like runtime.s, so plain `as file.s`
# accepts it), even though ferroc.s itself is Intel syntax.
s_text:       .asciz ".text\n"
s_globl:      .asciz ".global "
s_prologue:   .asciz "    push %rbp\n    mov %rsp, %rbp\n    sub $256, %rsp\n"
s_fallthrough: .asciz "    xor %eax, %eax\n    leave\n    ret\n"
s_leave_ret:  .asciz "    leave\n    ret\n"
s_mov_imm:    .asciz "    mov $"
s_mov_imm_suf: .asciz ", %rax\n"
s_mov_var:    .asciz "    mov -"
s_store_pre:  .asciz "    mov %rax, -"
s_store_rax:  .asciz "(%rbp)\n"
s_mov_pre:    .asciz "    mov "
s_comma_minus: .asciz ", -"
s_rbracket_nl: .asciz "(%rbp), %rax\n"
s_push_rax:   .asciz "    push %rax\n"
s_mov_pop:    .asciz "    mov %rax, %rcx\n    pop %rax\n"
s_add:        .asciz "    add %rcx, %rax\n"
s_sub:        .asciz "    sub %rcx, %rax\n"
s_imul:       .asciz "    imul %rcx, %rax\n"
s_div:        .asciz "    cqto\n    idiv %rcx\n"
s_setl:       .asciz "    cmp %rcx, %rax\n    setl %al\n    movzbq %al, %rax\n"
s_setg:       .asciz "    cmp %rcx, %rax\n    setg %al\n    movzbq %al, %rax\n"
s_neg:        .asciz "    neg %rax\n"
s_pop_pre:    .asciz "    pop "
s_call_pre:   .asciz "    call "
s_pad_sub:    .asciz "    sub $8, %rsp\n"
s_pad_add:    .asciz "    add $8, %rsp\n"

    .data
kw_table:
    .quad s_kw_fn, s_kw_let, s_kw_return, s_kw_if, s_kw_else
    .quad s_i64, s_kw_i32, s_kw_u8, s_kw_bool
arg_regs:
    .quad s_rdi, s_rsi, s_rdx, s_rcx, s_r8, s_r9

    .bss
src_buf:    .skip 65536
out_buf:    .skip 131072
tok_name:   .skip 64
fn_name:    .skip 64
let_name:   .skip 64
save_name:  .skip 64
var_names:  .skip 2048          # 32 entries x 64 bytes
call_names: .skip 4096          # 64 nesting slots x 64 bytes
var_offs:   .skip 256           # 32 qwords

in_path:    .skip 8
out_path:   .skip 8
in_fd:      .skip 8
out_fd:     .skip 8
src_len:    .skip 8
src_pos:    .skip 8
out_len:    .skip 8
tok_kind:   .skip 8
tok_val:    .skip 8
depth:      .skip 8
var_count:  .skip 8
call_depth: .skip 8
param_idx:  .skip 8
tmp_off:    .skip 8
tmp_idx:    .skip 8
tmp_i:      .skip 8

    .section .note.GNU-stack,"",@progbits
