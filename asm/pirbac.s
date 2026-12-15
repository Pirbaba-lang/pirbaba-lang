# =====================================================================
# pirbac.s -- the Pirba compiler, written in hand-written x86-64 asm.
#
# No libc, syscalls only.  This one assembly file assembles (as + ld)
# into a standalone compiler binary that reads a .prr file and writes a
# .s file:  pirbac input.prr output.s
#
# Pipeline inside this file (stages fused where asm makes fusion
# cheaper -- the parser emits code as it goes, single pass):
#   1. advance()      the LEXER   -- characters -> one "current token"
#   2. parse_*()      the PARSER  -- recursive descent, one function
#                                    per grammar rule (grammar below)
#   3. type + borrow  i64, [i64; N] arrays, &i64 / &mut i64,
#                     &[i64] / &mut [i64] slices and *i64 / *mut i64
#                     raw pointers are tracked in the variable table.
#                     A signature pre-scan types calls; a lexical
#                     borrow checker rejects conflicting borrows,
#                     mutation through shared references,
#                     use-after-move of &mut, and dangling references.
#                     Safe indexing is bounds-checked; raw-pointer
#                     deref/arithmetic, volatile MMIO access,
#                     get_unchecked and integer-to-pointer casts are
#                     gated behind `unsafe { }`.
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
# Limits of the current slice (documented in README-ASM.md):
#   * fixed 256-byte stack frame per function: 32 i64 slots of locals
#     (scalars, array elements, references and slice fat pointers
#     share the budget), max 32 live vars, max 64 functions
#   * max 6 argument registers (a slice takes two), identifiers up
#     to 63 chars, source up to 64 KiB
#   * i64, [i64; N] arrays, references, slices and raw pointers;
#     functions return i64 or a raw pointer, so references still
#     cannot escape a call yet
# =====================================================================

    .intel_syntax noprefix

# Token kinds: 0=EOF, 256=INT, 257=IDENT, 258=KEYWORD, 259=ARROW,
# 260='==', 261='!=', 262='<=', 263='>=', 264='&&', 265='||',
# 266='+=', 267='-=', 268='*=', 269='/=', 270='%=', 271='..',
# 272='::', 273='<<', 274='>>'; otherwise the
# ASCII code of the symbol itself ('+', '(', ...).

    .text
    .global _start

# ---------------------------------------------------------------------
# _start: pirbac <input.prr> <output.s>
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
    cmp rax, 262144
    jae .Lstart_src_big
    mov rdi, [in_fd]
    lea rsi, [src_buf]
    add rsi, rax                # cursor = src_buf + src_len
    mov rdx, 262144
    sub rdx, rax                # remaining space
    xor eax, eax                # SYS_read
    syscall
    test rax, rax
    js .Lstart_read_fail
    jz .Lstart_read_done        # 0 bytes = EOF
    add [src_len], rax
    jmp .Lstart_read_loop
.Lstart_read_done:

    call expand_mods            # splice `mod name;` files in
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
# Never returns. When a token position is known (pos_valid), the
# message gains a " (line L, column C)" suffix pointing at the
# start of the current token (tok_pos) -- roadmap Phase 0.
# ---------------------------------------------------------------------
fail:
    mov r8, rdi                 # r8 survives the write syscall
    xor ecx, ecx                # strlen
.Lfail_len:
    movzx eax, byte ptr [r8+rcx]
    test al, al
    jz .Lfail_trim
    inc rcx
    jmp .Lfail_len
.Lfail_trim:
    cmp qword ptr [pos_valid], 0
    je .Lfail_write
    test rcx, rcx
    jz .Lfail_write
    cmp byte ptr [r8+rcx-1], 10 # drop the trailing newline; the
    jne .Lfail_write            # location suffix adds its own
    dec rcx
.Lfail_write:
    mov edi, 2                  # stderr
    mov rsi, r8
    mov rdx, rcx
    mov eax, 1
    syscall
    cmp qword ptr [pos_valid], 0
    je .Lfail_exit
    # line/column of tok_pos: scan src_buf[0..tok_pos]
    mov r12, 1                  # line
    mov r13, 1                  # column
    xor ecx, ecx                # i
    lea rbx, [src_buf]
.Lfail_scan:
    cmp rcx, [tok_pos]
    jae .Lfail_suffix
    cmp rcx, [src_len]
    jae .Lfail_suffix
    cmp byte ptr [rbx+rcx], 10
    je .Lfail_newline
    inc r13
    jmp .Lfail_next
.Lfail_newline:
    inc r12
    mov r13, 1
.Lfail_next:
    inc rcx
    jmp .Lfail_scan
.Lfail_suffix:
    sub rsp, 80                 # suffix buffer; r9 = write cursor
    mov r9, rsp
    lea rsi, [msg_loc_line]     # " (line "
    call .Lfail_copy
    mov rax, r12
    call .Lfail_num
    lea rsi, [msg_loc_col]      # ", column "
    call .Lfail_copy
    mov rax, r13
    call .Lfail_num
    mov byte ptr [r9], ')'
    inc r9
    mov byte ptr [r9], 10
    inc r9
    mov edi, 2
    mov rsi, rsp
    mov rdx, r9
    sub rdx, rsp
    mov eax, 1
    syscall
    add rsp, 80
.Lfail_exit:
    mov edi, 1
    mov eax, 60
    syscall
# .Lfail_copy(rsi=NUL-terminated): append at r9, advance r9.
.Lfail_copy:
    movzx eax, byte ptr [rsi]
    test al, al
    jz .Lfail_copy_done
    mov byte ptr [r9], al
    inc r9
    inc rsi
    jmp .Lfail_copy
.Lfail_copy_done:
    ret
# .Lfail_num(rax=value): append decimal text at r9, advance r9.
.Lfail_num:
    push rbx
    push rcx
    push rdx
    sub rsp, 32
    lea rbx, [rsp+32]           # digits are built backwards
    mov ecx, 10
.Lfail_num_loop:
    xor edx, edx
    div rcx
    add dl, '0'
    dec rbx
    mov byte ptr [rbx], dl
    test rax, rax
    jnz .Lfail_num_loop
.Lfail_num_copy:
    lea rcx, [rsp+32]
    cmp rbx, rcx
    jae .Lfail_num_done
    movzx eax, byte ptr [rbx]
    mov byte ptr [r9], al
    inc r9
    inc rbx
    jmp .Lfail_num_copy
.Lfail_num_done:
    add rsp, 32
    pop rdx
    pop rcx
    pop rbx
    ret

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
    cmp rax, 1048576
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
    cmp al, 'A'                 # uppercase first: type names (Point)
    jb .Lis_no
    cmp al, 'Z'
    jbe .Lis_yes
    cmp al, 'a'
    jb .Lis_no
    cmp al, 'z'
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

# peek_next() -> rax = char after src_pos, or 0 at EOF.
# Preserves rbx, r8, r9 and r12 (the lexer's working registers).
peek_next:
    mov rax, [src_pos]
    inc rax
    cmp rax, [src_len]
    jae .Lpeek_eof
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    ret
.Lpeek_eof:
    xor eax, eax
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
    mov rdi, [src_pos]          # '/' starts a comment only before '/' or '*'
    inc rdi
    cmp rdi, [src_len]
    jae .Ladv_char
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rdi]
    cmp al, '*'
    je .Ladv_block_comment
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
.Ladv_block_comment:
    mov rax, [src_pos]
    mov [tok_pos], rax          # unterminated-comment errors point here
    mov qword ptr [pos_valid], 1
    add qword ptr [src_pos], 2
    mov ebx, 1                  # block comments nest, like Rust's
.Ladv_block_loop:
    mov rax, [src_pos]
    cmp rax, [src_len]
    jae .Ladv_unterminated_comment
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    mov r8d, eax                # current char
    mov rdi, [src_pos]
    inc rdi
    cmp rdi, [src_len]
    jae .Ladv_block_next
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rdi]
    cmp r8b, '/'
    jne .Ladv_block_close
    cmp al, '*'
    jne .Ladv_block_next
    inc ebx
    add qword ptr [src_pos], 2
    jmp .Ladv_block_loop
.Ladv_block_close:
    cmp r8b, '*'
    jne .Ladv_block_next
    cmp al, '/'
    jne .Ladv_block_next
    dec ebx
    add qword ptr [src_pos], 2
    test ebx, ebx
    jz .Ladv_skip
    jmp .Ladv_block_loop
.Ladv_block_next:
    inc qword ptr [src_pos]
    jmp .Ladv_block_loop
.Ladv_unterminated_comment:
    lea rdi, [msg_unterminated_comment]
    call fail
.Ladv_ws:
    inc qword ptr [src_pos]
    jmp .Ladv_skip

    # ---- one real token ----
.Ladv_char:
    mov rax, [src_pos]
    mov [tok_pos], rax          # error positions point at this token
    mov qword ptr [pos_valid], 1
    cmp rax, [src_len]
    jae .Ladv_eof
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    mov r8d, eax                # r8 = the char (helpers preserve r8)
    cmp al, '"'
    je .Ladv_string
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
    call peek_next              # rax = next char, or 0 at EOF; r8 survives
    mov r9d, eax
    cmp r8b, '-'
    jne .Ladv_check_plus
    cmp r9b, '>'
    je .Ladv_arrow
    cmp r9b, '='
    je .Ladv_minus_assign
    jmp .Ladv_symbol
.Ladv_check_plus:
    cmp r8b, '+'
    jne .Ladv_check_star
    cmp r9b, '='
    je .Ladv_plus_assign
    jmp .Ladv_symbol
.Ladv_check_star:
    cmp r8b, '*'
    jne .Ladv_check_slash
    cmp r9b, '='
    je .Ladv_star_assign
    jmp .Ladv_symbol
.Ladv_check_slash:
    cmp r8b, '/'
    jne .Ladv_check_percent
    cmp r9b, '='
    je .Ladv_slash_assign
    jmp .Ladv_symbol
.Ladv_check_percent:
    cmp r8b, '%'
    jne .Ladv_check_eq
    cmp r9b, '='
    je .Ladv_percent_assign
    jmp .Ladv_symbol
.Ladv_check_eq:
    cmp r8b, '='
    jne .Ladv_check_bang
    cmp r9b, '='
    je .Ladv_eqeq
    jmp .Ladv_symbol
.Ladv_check_bang:
    cmp r8b, '!'
    jne .Ladv_check_lt
    cmp r9b, '='
    je .Ladv_ne
    jmp .Ladv_symbol
.Ladv_check_lt:
    cmp r8b, '<'
    jne .Ladv_check_gt
    cmp r9b, '='
    je .Ladv_le
    cmp r9b, '<'
    je .Ladv_shl
    jmp .Ladv_symbol
.Ladv_check_gt:
    cmp r8b, '>'
    jne .Ladv_check_and
    cmp r9b, '='
    je .Ladv_ge
    cmp r9b, '>'
    je .Ladv_shr
    jmp .Ladv_symbol
.Ladv_check_and:
    cmp r8b, '&'
    jne .Ladv_check_or
    cmp r9b, '&'
    je .Ladv_andand
    jmp .Ladv_symbol            # single '&' starts a borrow / ref type
.Ladv_check_or:
    cmp r8b, '|'
    jne .Ladv_check_dot
    cmp r9b, '|'
    je .Ladv_oror
    jmp .Ladv_symbol            # single '|' is bitwise or
.Ladv_check_dot:
    cmp r8b, '.'
    jne .Ladv_check_colon
    cmp r9b, '.'
    je .Ladv_dotdot
    jmp .Ladv_symbol            # single '.' is .len() / field access
.Ladv_check_colon:
    cmp r8b, ':'
    jne .Ladv_symbol
    cmp r9b, ':'
    je .Ladv_coloncolon
    jmp .Ladv_symbol            # single ':' is a type annotation
.Ladv_coloncolon:
    mov eax, 272                # '::' enum variant path
    jmp .Ladv_two_char
.Ladv_arrow:
    mov eax, 259
    jmp .Ladv_two_char
.Ladv_eqeq:
    mov eax, 260
    jmp .Ladv_two_char
.Ladv_ne:
    mov eax, 261
    jmp .Ladv_two_char
.Ladv_le:
    mov eax, 262
    jmp .Ladv_two_char
.Ladv_ge:
    mov eax, 263
    jmp .Ladv_two_char
.Ladv_andand:
    mov eax, 264
    jmp .Ladv_two_char
.Ladv_oror:
    mov eax, 265
    jmp .Ladv_two_char
.Ladv_plus_assign:
    mov eax, 266
    jmp .Ladv_two_char
.Ladv_minus_assign:
    mov eax, 267
    jmp .Ladv_two_char
.Ladv_star_assign:
    mov eax, 268
    jmp .Ladv_two_char
.Ladv_slash_assign:
    mov eax, 269
    jmp .Ladv_two_char
.Ladv_percent_assign:
    mov eax, 270
    jmp .Ladv_two_char
.Ladv_shl:
    mov eax, 273                # '<<'
    jmp .Ladv_two_char
.Ladv_shr:
    mov eax, 274                # '>>'
    jmp .Ladv_two_char
.Ladv_dotdot:
    mov eax, 271
.Ladv_two_char:
    mov [tok_kind], rax
    mov [tok_val], rax
    add qword ptr [src_pos], 2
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

# String literal: bytes go into str_pool, token kind 275 with
# tok_val = pool entry index.  Escapes: \n \t \r \\ \" \0.
.Ladv_string:
    cmp qword ptr [str_count], 1024
    jae .Ladv_string_too_many
    inc qword ptr [src_pos]     # consume opening quote
    mov rax, [str_count]
    lea rcx, [str_offsets]
    mov rdx, [str_pool_len]
    mov [rcx+rax*8], rdx
    xor ebx, ebx                # bytes in this literal
.Ladv_string_loop:
    mov rax, [src_pos]
    cmp rax, [src_len]
    jae .Ladv_string_unterminated
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    cmp al, '"'
    je .Ladv_string_done
    cmp al, 10                  # raw newline ends nothing: error
    je .Ladv_string_unterminated
    cmp al, 92                  # backslash escape
    je .Ladv_string_escape
    jmp .Ladv_string_store
.Ladv_string_escape:
    inc qword ptr [src_pos]
    mov rax, [src_pos]
    cmp rax, [src_len]
    jae .Ladv_string_unterminated
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    cmp al, 'n'
    je .Ladv_esc_n
    cmp al, 't'
    je .Ladv_esc_t
    cmp al, 'r'
    je .Ladv_esc_r
    cmp al, '0'
    je .Ladv_esc_0
    cmp al, 92
    je .Ladv_string_store
    cmp al, '"'
    je .Ladv_string_store
    lea rdi, [msg_bad_escape]
    call fail
.Ladv_esc_n:
    mov eax, 10
    jmp .Ladv_string_store
.Ladv_esc_t:
    mov eax, 9
    jmp .Ladv_string_store
.Ladv_esc_r:
    mov eax, 13
    jmp .Ladv_string_store
.Ladv_esc_0:
    xor eax, eax
.Ladv_string_store:
    mov rcx, [str_pool_len]
    cmp rcx, 65536
    jae .Ladv_string_too_many
    lea rdx, [str_pool]
    mov [rdx+rcx], al
    inc qword ptr [str_pool_len]
    inc rbx
    inc qword ptr [src_pos]
    jmp .Ladv_string_loop
.Ladv_string_done:
    inc qword ptr [src_pos]     # consume closing quote
    mov rax, [str_count]
    lea rcx, [str_lens]
    mov [rcx+rax*8], rbx
    mov [tok_val], rax
    inc qword ptr [str_count]
    mov qword ptr [tok_kind], 275
    jmp .Ladv_ret
.Ladv_string_unterminated:
    lea rdi, [msg_unterminated_string]
    call fail
.Ladv_string_too_many:
    lea rdi, [msg_string_too_large]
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
    cmp rbx, 63
    jae .Ladv_ident_too_long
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
    cmp r12, 30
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

.Ladv_ident_too_long:
    lea rdi, [msg_ident_too_long]
    call fail

.Ladv_digit:
    xor ebx, ebx                # rbx = the accumulating value
    mov rax, [src_pos]          # 0x... hex literal (MMIO addresses)
    lea rcx, [src_buf]
    cmp byte ptr [rcx+rax], '0'
    jne .Ladv_digit_loop
    inc rax
    cmp rax, [src_len]
    jae .Ladv_digit_loop
    cmp byte ptr [rcx+rax], 'x'
    je .Ladv_hex
    cmp byte ptr [rcx+rax], 'X'
    je .Ladv_hex
    cmp byte ptr [rcx+rax], 'b'
    je .Ladv_binary
    cmp byte ptr [rcx+rax], 'B'
    jne .Ladv_digit_loop
.Ladv_binary:
    add qword ptr [src_pos], 2
    xor r12d, r12d              # binary digits read
.Ladv_bin_loop:
    mov rax, [src_pos]
    cmp rax, [src_len]
    jae .Ladv_bin_done
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    cmp al, '_'
    je .Ladv_bin_skip
    cmp al, '0'
    jb .Ladv_bin_done
    cmp al, '1'
    ja .Ladv_bin_done
    sub eax, 48
    mov r8d, eax
    mov rax, 4611686018427387903 # i64::MAX >> 1
    cmp rbx, rax
    ja .Ladv_int_too_large
    shl rbx, 1
    add rbx, r8
    inc r12
.Ladv_bin_skip:
    inc qword ptr [src_pos]
    jmp .Ladv_bin_loop
.Ladv_bin_done:
    test r12, r12
    jz .Ladv_bad_char           # bare 0b with no digits
    jmp .Ladv_digit_done
.Ladv_hex:
    add qword ptr [src_pos], 2
    xor r12d, r12d              # hex digits read
.Ladv_hex_loop:
    mov rax, [src_pos]
    cmp rax, [src_len]
    jae .Ladv_hex_done
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    cmp al, '_'
    je .Ladv_hex_skip
    cmp al, '0'
    jb .Ladv_hex_done
    cmp al, '9'
    jbe .Ladv_hex_digit
    cmp al, 'a'
    jb .Ladv_hex_upper
    cmp al, 'f'
    ja .Ladv_hex_done
    sub eax, 87                 # 'a' -> 10
    jmp .Ladv_hex_accum
.Ladv_hex_upper:
    cmp al, 'A'
    jb .Ladv_hex_done
    cmp al, 'F'
    ja .Ladv_hex_done
    sub eax, 55                 # 'A' -> 10
    jmp .Ladv_hex_accum
.Ladv_hex_digit:
    sub eax, 48
.Ladv_hex_accum:
    mov r8d, eax
    mov rax, 576460752303423487 # i64::MAX >> 4
    cmp rbx, rax
    ja .Ladv_int_too_large
    shl rbx, 4
    add rbx, r8
    inc r12
.Ladv_hex_skip:
    inc qword ptr [src_pos]
    jmp .Ladv_hex_loop
.Ladv_hex_done:
    test r12, r12
    jz .Ladv_bad_char           # bare 0x with no digits
    jmp .Ladv_digit_done
.Ladv_digit_loop:
    mov rax, [src_pos]
    cmp rax, [src_len]
    jae .Ladv_digit_done
    lea rcx, [src_buf]
    movzx eax, byte ptr [rcx+rax]
    cmp al, '_'
    je .Ladv_digit_skip
    cmp al, '0'
    jb .Ladv_digit_done
    cmp al, '9'
    ja .Ladv_digit_done
    sub eax, 48                 # ASCII -> numeric digit
    mov r8d, eax                # keep the digit across the bound check
    mov rax, 922337203685477580 # floor(i64::MAX / 10)
    cmp rbx, rax
    ja .Ladv_int_too_large
    jb .Ladv_digit_accum
    cmp r8, 7                   # i64::MAX ends in 7
    ja .Ladv_int_too_large
.Ladv_digit_accum:
    imul rbx, rbx, 10
    add rbx, r8
    inc qword ptr [src_pos]
    jmp .Ladv_digit_loop
.Ladv_digit_skip:
    inc qword ptr [src_pos]
    jmp .Ladv_digit_loop
.Ladv_digit_done:
    mov [tok_val], rbx
    mov qword ptr [tok_kind], 256
    jmp .Ladv_ret

.Ladv_int_too_large:
    lea rdi, [msg_int_too_large]
    call fail

.Ladv_eof:
    mov rax, [src_pos]
    mov [tok_pos], rax
    mov qword ptr [pos_valid], 1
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

# tok_is_kw(rdi=name) -> rax = 1 if the current token is that keyword.
tok_is_kw:
    cmp qword ptr [tok_kind], 258
    jne .Ltokkw_no
    mov rsi, rdi
    lea rdi, [tok_name]
    jmp str_eq
.Ltokkw_no:
    xor eax, eax
    ret

# ---------------------------------------------------------------------
# Variable slots for the function being compiled.
# The frame holds 32 i64 slots.  A scalar takes one slot; an
# [i64; N] array takes N.  var_off is the positive offset of the
# scalar / of array element 0, so element i is at
# [rbp - var_off + i*8] -- ascending addresses, ready for slices.
# Lookup scans newest-first, so a later `let` shadows an earlier one.
# Leaving a block restores var_count and frame_slots, which ends
# inner scopes and lets sibling blocks reuse their slots.
# ---------------------------------------------------------------------
# register_var(rdi=name, rsi=mutable, rdx=kind, rcx=len, r8=offset)
#   kind 0=i64, 1=[i64; len], 2=&i64, 3=&mut i64, 4=&[i64],
#   5=&mut [i64].  A slice is a fat pointer: ptr slot at var_off,
#   length slot at var_off-8.
#   offset 0 = allocate frame slots here; nonzero = caller already
#   reserved the slots (array literals store elements before the
#   name enters scope).  Returns rax = offset.
note_frame_slots:               # track the high-water mark for exact frames
    push rax
    push rcx
    mov rax, [frame_slots]
    cmp rax, [max_frame_slots]
    jbe .Lnfs_done
    mov [max_frame_slots], rax
.Lnfs_done:
    pop rcx
    pop rax
    ret

register_var:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    mov r15, r8
    mov rax, [var_count]
    cmp rax, 128
    jae .Lreg_fail
    test r15, r15
    jnz .Lreg_have_offset
    mov rax, 1                  # scalar / reference / raw-pointer slots
    cmp r13, 1
    je .Lreg_array_slots
    cmp r13, 4
    je .Lreg_slice_slots
    cmp r13, 5
    je .Lreg_slice_slots
    cmp r13, 9
    je .Lreg_slice_slots        # enum: tag + payload
    cmp r13, 15
    je .Lreg_slice_slots        # &str fat pointer: ptr + len
    cmp r13, 8
    jne .Lreg_slots
    lea rax, [struct_field_counts]
    mov rax, [rax+r14*8]        # struct slots = field count
    jmp .Lreg_slots
.Lreg_slice_slots:
    mov rax, 2                  # slice fat pointer: ptr + len
    jmp .Lreg_slots
.Lreg_array_slots:
    mov rax, r14                # array slots = length
.Lreg_slots:
    mov rcx, [frame_slots]
    add rcx, rax
    cmp rcx, 256
    ja .Lreg_frame_full
    mov [frame_slots], rcx
    call note_frame_slots
    mov r15, rcx
    shl r15, 3                  # offset = frame_slots * 8
.Lreg_have_offset:
    mov rax, [var_count]
    shl rax, 6                  # entry = var_names + count*64
    lea rdi, [var_names]
    add rdi, rax
    mov rsi, rbx
    call copy_name
    mov rcx, [var_count]
    lea rdx, [var_offs]
    mov [rdx+rcx*8], r15
    lea rdx, [var_muts]
    mov [rdx+rcx*8], r12
    lea rdx, [var_kinds]
    mov [rdx+rcx*8], r13
    lea rdx, [var_lens]
    mov [rdx+rcx*8], r14
    lea rdx, [var_shared_borrows]
    mov qword ptr [rdx+rcx*8], 0
    lea rdx, [var_mut_borrowed]
    mov qword ptr [rdx+rcx*8], 0
    lea rdx, [var_borrow_origin]
    mov qword ptr [rdx+rcx*8], -1
    lea rdx, [var_borrow_mode]
    mov qword ptr [rdx+rcx*8], 0
    lea rdx, [var_moved]
    mov qword ptr [rdx+rcx*8], 0
    inc qword ptr [var_count]
    mov rax, r15
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.Lreg_fail:
    lea rdi, [msg_too_many_vars]
    jmp fail
.Lreg_frame_full:
    lea rdi, [msg_frame_full]
    jmp fail

# lookup_var(rdi=name) -> rax = offset; sets found / found_mut /
# found_kind / found_len.  Check `found`, not rax: a zero-length
# array at the frame base legitimately has offset 0.
lookup_var:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, [var_count]        # scan newest-first for shadowing
.Llv_loop:
    test r12, r12
    jz .Llv_notfound
    dec r12
    mov rcx, r12
    shl rcx, 6
    lea rdi, [var_names]
    add rdi, rcx
    mov rsi, rbx
    call str_eq
    test eax, eax
    jnz .Llv_found
    jmp .Llv_loop
.Llv_found:
    mov qword ptr [found], 1
    mov [found_index], r12
    lea rax, [var_muts]
    mov rax, [rax+r12*8]
    mov [found_mut], rax
    lea rax, [var_kinds]
    mov rax, [rax+r12*8]
    mov [found_kind], rax
    lea rax, [var_lens]
    mov rax, [rax+r12*8]
    mov [found_len], rax
    lea rax, [var_offs]
    mov rax, [rax+r12*8]
    jmp .Llv_done
.Llv_notfound:
    mov qword ptr [found], 0
    mov qword ptr [found_index], -1
    mov qword ptr [found_mut], 0
    mov qword ptr [found_kind], 0
    mov qword ptr [found_len], 0
    xor eax, eax
.Llv_done:
    pop r12
    pop rbx
    ret

# ---------------------------------------------------------------------
# Borrow checker (lexical, like pre-NLL Rust -- conservative).
# Every place tracks active shared borrows and whether a mutable
# borrow is active.  A reference variable records the place it
# borrows (origin) and the mode; leaving its scope releases it.
# Temporary borrows (call arguments, *&x) live on a temp stack and
# are released after the call / statement / condition.
# Rules: many & XOR one &mut; no direct read while &mut is active;
# no direct write while any borrow is active; &mut moves, & copies.
# ---------------------------------------------------------------------
acquire_borrow:                 # rdi=origin index, rsi=mode 1/2
    cmp rdi, 0
    jl .Lab_done
    cmp rsi, 2
    je .Lab_mut
    lea rax, [var_mut_borrowed]
    cmp qword ptr [rax+rdi*8], 0
    jne .Lab_conflict
    lea rax, [var_shared_borrows]
    inc qword ptr [rax+rdi*8]
    ret
.Lab_mut:
    lea rax, [var_shared_borrows]
    cmp qword ptr [rax+rdi*8], 0
    jne .Lab_conflict
    lea rax, [var_mut_borrowed]
    cmp qword ptr [rax+rdi*8], 0
    jne .Lab_conflict
    mov qword ptr [rax+rdi*8], 1
.Lab_done:
    ret
.Lab_conflict:
    lea rdi, [msg_borrow_conflict]
    jmp fail

release_borrow:                 # rdi=origin index, rsi=mode 1/2
    cmp rdi, 0
    jl .Lrb_done
    cmp rsi, 2
    je .Lrb_mut
    lea rax, [var_shared_borrows]
    cmp qword ptr [rax+rdi*8], 0
    je .Lrb_done
    dec qword ptr [rax+rdi*8]
    ret
.Lrb_mut:
    lea rax, [var_mut_borrowed]
    mov qword ptr [rax+rdi*8], 0
.Lrb_done:
    ret

temp_push:                      # rdi=origin, rsi=mode (release later)
    cmp rdi, 0
    jl .Ltp_done
    mov rax, [temp_depth]
    cmp rax, 64
    jae .Ltp_fail
    lea rcx, [temp_origins]
    mov [rcx+rax*8], rdi
    lea rcx, [temp_modes]
    mov [rcx+rax*8], rsi
    inc qword ptr [temp_depth]
.Ltp_done:
    ret
.Ltp_fail:
    lea rdi, [msg_borrow_conflict]
    jmp fail

release_temps:                  # rdi=checkpoint depth
    push rbx
    mov rbx, rdi
.Lrt_loop:
    mov rax, [temp_depth]
    cmp rax, rbx
    jbe .Lrt_done
    dec rax
    mov [temp_depth], rax
    lea rcx, [temp_origins]
    mov rdi, [rcx+rax*8]
    lea rcx, [temp_modes]
    mov rsi, [rcx+rax*8]
    call release_borrow
    jmp .Lrt_loop
.Lrt_done:
    pop rbx
    ret

check_read_place:               # rdi=var index: no read under &mut
    cmp rdi, 0
    jl .Lcrp_done
    lea rax, [var_mut_borrowed]
    cmp qword ptr [rax+rdi*8], 0
    jne .Lcrp_conflict
.Lcrp_done:
    ret
.Lcrp_conflict:
    lea rdi, [msg_borrow_conflict]
    jmp fail

check_write_place:              # rdi=var index: no write under borrow
    cmp rdi, 0
    jl .Lcwp_done
    lea rax, [var_shared_borrows]
    cmp qword ptr [rax+rdi*8], 0
    jne .Lcwp_conflict
    lea rax, [var_mut_borrowed]
    cmp qword ptr [rax+rdi*8], 0
    jne .Lcwp_conflict
.Lcwp_done:
    ret
.Lcwp_conflict:
    lea rdi, [msg_borrow_conflict]
    jmp fail

# check_ref_use(rdi=var index, rsi=kind): moved &mut is dead; a
# &mut with an active reborrow is frozen until the reborrow ends.
check_ref_use:
    lea rax, [var_moved]
    cmp qword ptr [rax+rdi*8], 0
    jne .Lcru_moved
    cmp rsi, 3
    je .Lcru_mut
    cmp rsi, 5
    je .Lcru_mut
    lea rax, [var_mut_borrowed]
    cmp qword ptr [rax+rdi*8], 0
    jne .Lcru_conflict
    ret
.Lcru_mut:
    lea rax, [var_shared_borrows]
    cmp qword ptr [rax+rdi*8], 0
    jne .Lcru_conflict
    lea rax, [var_mut_borrowed]
    cmp qword ptr [rax+rdi*8], 0
    jne .Lcru_conflict
    ret
.Lcru_moved:
    lea rdi, [msg_use_moved]
    jmp fail
.Lcru_conflict:
    lea rdi, [msg_borrow_conflict]
    jmp fail

check_unsafe:                   # raw-pointer operations gate here
    cmp qword ptr [unsafe_depth], 0
    je .Lcu_fail
    ret
.Lcu_fail:
    lea rdi, [msg_unsafe_required]
    jmp fail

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

# Bounds check: index in rax (or rcx), length in rdi.  The unsigned
# compare catches negative indexes too (they are huge unsigned).
# Failure jumps to the runtime panic handler: message + exit 1.
emit_bounds_rax:                # rdi = length
    push rdi
    lea rdi, [s_cmp_imm]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_bounds_rax]
    call out_s
    ret

emit_bounds_rcx:                # rdi = length
    push rdi
    lea rdi, [s_cmp_imm]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_bounds_rcx]
    call out_s
    ret

emit_array_load:                # rdi = base offset; index in rax
    push rdi                    # -> mov -<off>(%rbp,%rax,8), %rax
    lea rdi, [s_mov_var]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_array_load_suf]
    call out_s
    ret

emit_array_store:               # rdi = base offset; index in rcx,
    push rdi                    # value in rax
    lea rdi, [s_store_pre]      # -> mov %rax, -<off>(%rbp,%rcx,8)
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_array_store_suf]
    call out_s
    ret

emit_lea_var:                   # rdi = offset -> lea -<off>(%rbp), %rax
    push rdi
    lea rdi, [s_lea_var]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_rbracket_nl]
    call out_s
    ret

emit_mov_rdx_imm:               # rdi = value -> mov $<v>, %rdx
    push rdi
    lea rdi, [s_mov_rdx_imm]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_mov_rdx_suf]
    call out_s
    ret

emit_store_rdx:                 # rdi = offset -> mov %rdx, -<off>(%rbp)
    push rdi
    lea rdi, [s_store_rdx_pre]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_store_rax]
    call out_s
    ret

emit_load_rdx_var:              # rdi = offset -> mov -<off>(%rbp), %rdx
    push rdi
    lea rdi, [s_mov_var]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_load_rdx_suf]
    call out_s
    ret

emit_slice_bounds_rax:          # rdi = length-slot offset; index in rax
    push rdi
    lea rdi, [s_cmp_var_pre]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_slice_bounds_suf]
    call out_s
    ret

emit_range_bounds_rax:          # rdi = length; end in rax, end<=len ok
    push rdi
    lea rdi, [s_cmp_imm]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_range_bounds_rax]
    call out_s
    ret

emit_range_slice_bounds_rax:    # rdi = length-slot offset; end in rax
    push rdi
    lea rdi, [s_cmp_var_pre]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_range_slice_bounds_suf]
    call out_s
    ret

emit_slice_load:                # rdi = ptr-slot offset; index in rax
    push rdi
    lea rdi, [s_slice_load_pre]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_slice_load_suf]
    call out_s
    ret

emit_slice_store:               # rdi = ptr-slot offset; index in rcx,
    push rdi                    # value in rax
    lea rdi, [s_slice_load_pre]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_slice_store_suf]
    call out_s
    ret

emit_lea_elem:                  # rdi = base offset; index in rax
    push rdi
    lea rdi, [s_lea_var]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_lea_elem_suf]
    call out_s
    ret

emit_lea_slice_elem:            # rdi = ptr-slot offset; index in rax
    push rdi
    lea rdi, [s_slice_load_pre]
    call out_s
    pop rdi
    call out_int
    lea rdi, [s_lea_slice_elem_suf]
    call out_s
    ret

emit_store_arg:                 # rdi = offset, rsi = arg slot index
    cmp rsi, 6
    jae .Luea_stack_arg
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
.Luea_stack_arg:                # slot >= 6: at 16+(slot-6)*8(%rbp)
    mov [tmp_off], rdi
    mov rax, rsi
    sub rax, 6
    shl rax, 3
    add rax, 16
    mov [tmp_idx], rax
    lea rdi, [s_mov_pre]
    call out_s
    mov rdi, [tmp_idx]
    call out_int
    lea rdi, [s_rbp_rax]
    call out_s
    lea rdi, [s_mov_rax_minus]
    call out_s
    mov rdi, [tmp_off]
    call out_int
    lea rdi, [s_store_rax]
    call out_s
    ret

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

# Control-flow labels are .Lpirba_<n>, unique across the whole program.
new_label:                      # -> rax = fresh label id
    inc qword ptr [label_counter]
    mov rax, [label_counter]
    ret

emit_label:                     # rdi = label id -> ".Lpirba_<id>:\n"
    push rdi
    lea rdi, [s_label_pre]
    call out_s
    pop rdi
    call out_int
    mov edi, ':'
    call out_ch
    mov edi, 10
    call out_ch
    ret

emit_jump:                      # rdi = jump template, rsi = label id
    push rsi
    call out_s                  # template ends with ".Lpirba_"
    pop rdi
    call out_int
    mov edi, 10
    call out_ch
    ret

# =====================================================================
# STAGES 2+4: PARSER, emitting asm as it goes (single pass).
# Grammar:
#   program    := fn_decl+
#   fn_decl    := 'fn' IDENT '(' params? ')' '->' 'i64' block
#   param      := 'mut'? IDENT ':' type   (arrays by slice, not value)
#   block      := '{' stmt* '}'
#   stmt       := block
#               | 'let' 'mut'? IDENT ':' type '=' initializer ';'
#               | IDENT assign_op expr ';'      (mutable vars only)
#               | IDENT '[' expr ']' assign_op expr ';'
#               | '*' IDENT assign_op expr ';'  (through &mut only)
#               | IDENT '(' args? ')' ';'       (call statement)
#               | 'if' expr block ('else' (block | if_stmt))?
#               | 'while' expr block
#               | 'loop' block
#               | 'break' ';' | 'continue' ';'
#               | 'return' expr ';' | ';'
#   type       := 'i64' | '[' 'i64' ';' INT ']'
#               | '&' 'mut'? 'i64' | '&' 'mut'? '[' 'i64' ']'
#   initializer:= expr                          (scalar)
#               | '[' (expr (',' expr)* ','?)? ']'   (array list)
#               | '[' expr ';' INT ']'          (array repeat)
#               | ref_expr                      (reference / slice)
#   ref_expr   := borrow | IDENT                (copy & / move &mut)
#               | '(' ref_expr ')'
#   borrow     := '&' 'mut'? IDENT              (scalar or whole array)
#               | '&' 'mut'? IDENT '[' expr ']' (element)
#               | '&' 'mut'? IDENT '[' expr? '..' expr? ']' (subslice)
#               | '&' 'mut'? '*' IDENT          (reborrow)
#   assign_op  := '=' | '+=' | '-=' | '*=' | '/=' | '%='
#   expr       := or_expr               (loosest, always i64)
#   or_expr    := and_expr ('||' and_expr)*       (short-circuit)
#   and_expr   := comparison ('&&' comparison)*   (short-circuit)
#   comparison := add (('<'|'>'|'<='|'>='|'=='|'!=') add)*
#   add        := mul (('+'|'-') mul)*
#   mul        := unary (('*'|'/'|'%') unary)*
#   unary      := ('-'|'!'|'+') unary | '*' borrow | '*' IDENT | atom
#   atom       := INT | 'true' | 'false' | IDENT
#               | IDENT '[' expr ']'            (bounds-checked)
#               | IDENT '.' 'len' '(' ')'       (array or slice)
#               | IDENT '(' args? ')' | '(' expr ')'
# =====================================================================

# parse_type: current token starts a type; sets type_kind/type_len
# and advances past it.  Kinds: 0=i64 1=[i64;N] 2=&i64 3=&mut i64
# 4=&[i64] 5=&mut [i64] 6=*i64 7=*mut i64 8=struct 9=enum
# 10=&Struct 11=&mut Struct 12=bool.
# skip_generic_params: '<' ... '>' if present (monomorphized i64)
skip_generic_params:
    cmp qword ptr [tok_kind], '<'
    jne .Lsgp_done
    push 0
.Lsgp_loop:
    cmp qword ptr [tok_kind], '<'
    jne .Lsgp_not_open
    inc qword ptr [rsp]
.Lsgp_not_open:
    cmp qword ptr [tok_kind], '>'
    jne .Lsgp_next
    dec qword ptr [rsp]
    cmp qword ptr [rsp], 0
    je .Lsgp_close
.Lsgp_next:
    call advance
    jmp .Lsgp_loop
.Lsgp_close:
    pop rax
    call advance
.Lsgp_done:
    ret

parse_type:
    cmp qword ptr [tok_kind], '&'
    je .Lpt_ref
    cmp qword ptr [tok_kind], '*'
    je .Lpt_raw_ptr
    cmp qword ptr [tok_kind], '['
    je .Lpt_array
    cmp qword ptr [tok_kind], 257
    je .Lpt_named
    lea rdi, [s_kw_bool]
    call tok_is_kw
    test eax, eax
    jz .Lpt_u8
    call advance
    mov qword ptr [type_kind], 12
    mov qword ptr [type_len], 1
    ret
.Lpt_u8:
    lea rdi, [s_kw_u8]
    call tok_is_kw
    test eax, eax
    jz .Lpt_usize
    call advance
    mov qword ptr [type_kind], 13
    mov qword ptr [type_len], 1
    ret
.Lpt_usize:
    lea rdi, [s_kw_usize]
    call tok_is_kw
    test eax, eax
    jz .Lpt_i64
    call advance
    mov qword ptr [type_kind], 14
    mov qword ptr [type_len], 1
    ret
.Lpt_i64:
    lea rdi, [s_i64]
    call expect_kw
    call advance
    mov qword ptr [type_kind], 0
    mov qword ptr [type_len], 1
    ret
.Lpt_named:                     # struct or enum type name
    lea rdi, [type_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    call skip_generic_params
    lea rdi, [type_name]
    call lookup_struct
    cmp rax, 0
    jl .Lpt_named_enum
    mov qword ptr [type_kind], 8
    mov [type_len], rax
    ret
.Lpt_named_enum:
    lea rdi, [type_name]
    call lookup_enum
    cmp rax, 0
    jl .Lpt_unknown_type
    mov qword ptr [type_kind], 9
    mov [type_len], rax
    ret
.Lpt_unknown_type:
    mov qword ptr [type_kind], 0
    mov qword ptr [type_len], 1
    ret
.Lpt_raw_ptr:
    call advance                # consume '*'
    push 0                      # mutable flag
    lea rdi, [s_kw_mut]
    call tok_is_kw
    test eax, eax
    jz .Lpt_raw_target
    mov qword ptr [rsp], 1
    call advance
.Lpt_raw_target:
    lea rdi, [s_i64]
    call expect_kw
    call advance
    pop rax
    add rax, 6                  # *i64 / *mut i64
    mov [type_kind], rax
    mov qword ptr [type_len], 1
    ret
.Lpt_ref:
    call advance                # consume '&'
    cmp qword ptr [tok_kind], 39
    jne .Lpt_ref_mut
    call advance
    cmp qword ptr [tok_kind], 257
    jne .Lpt_fail
    call advance
.Lpt_ref_mut:
    push 0                      # mutable flag
    lea rdi, [s_kw_mut]
    call tok_is_kw
    test eax, eax
    jz .Lpt_ref_target
    mov qword ptr [rsp], 1
    call advance
.Lpt_ref_target:
    cmp qword ptr [tok_kind], '['
    je .Lpt_slice
    cmp qword ptr [tok_kind], 257
    je .Lpt_ref_struct
    lea rdi, [s_kw_str]
    call tok_is_kw
    test eax, eax
    jz .Lpt_ref_i64
    cmp qword ptr [rsp], 0     # &mut str does not exist
    jne .Lpt_fail
    call advance
    pop rax
    mov qword ptr [type_kind], 15
    mov qword ptr [type_len], 0
    ret
.Lpt_ref_i64:
    lea rdi, [s_i64]
    call expect_kw
    call advance
    pop rax
    add rax, 2                  # &i64 / &mut i64
    mov [type_kind], rax
    mov qword ptr [type_len], 1
    ret
.Lpt_ref_struct:                # &Struct / &mut Struct; mut flag on stack
    lea rdi, [type_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    lea rdi, [type_name]
    call lookup_struct
    cmp rax, 0
    jl .Lpt_unknown_type
    mov [type_len], rax
    pop rax
    add rax, 10                 # &Struct / &mut Struct
    mov [type_kind], rax
    ret
.Lpt_slice:
    call advance                # consume '['
    lea rdi, [s_i64]
    call expect_kw
    call advance
    mov edi, ']'
    call expect_kind
    call advance
    pop rax
    add rax, 4                  # &[i64] / &mut [i64]
    mov [type_kind], rax
    mov qword ptr [type_len], 0
    ret
.Lpt_array:
    call advance                # consume '['
    lea rdi, [s_i64]
    call expect_kw
    call advance
    mov edi, ';'
    call expect_kind
    call advance
    cmp qword ptr [tok_kind], 256
    jne .Lpt_fail
    mov rax, [tok_val]
    cmp rax, 128
    ja .Lpt_too_large
    mov [type_len], rax
    mov qword ptr [type_kind], 1
    call advance
    mov edi, ']'
    call expect_kind
    call advance
    ret
.Lpt_too_large:
    lea rdi, [msg_array_too_large]
    jmp fail
.Lpt_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# lookup_fn(rdi=name) -> rax = signature index or -1;
# sets sig_param_count when found.
lookup_fn:
    push rbx
    push r12
    mov rbx, rdi
    xor r12d, r12d
.Llf_loop:
    cmp r12, [fn_count]
    jae .Llf_notfound
    mov rcx, r12
    shl rcx, 6
    lea rdi, [fn_names]
    add rdi, rcx
    mov rsi, rbx
    call str_eq
    test eax, eax
    jnz .Llf_found
    inc r12
    jmp .Llf_loop
.Llf_found:
    lea rax, [fn_param_counts]
    mov rax, [rax+r12*8]
    mov [sig_param_count], rax
    lea rax, [fn_return_kinds]
    mov rax, [rax+r12*8]
    mov [sig_return_kind], rax
    mov rax, r12
    pop r12
    pop rbx
    ret
.Llf_notfound:
    mov qword ptr [sig_param_count], 0
    mov qword ptr [sig_return_kind], 0
    mov rax, -1
    pop r12
    pop rbx
    ret

# scan_signatures: first pass over the token stream collecting every
# fn signature, so calls can be type-checked (including forward and
# recursive calls) and duplicate / missing-main errors are caught
# before codegen.  Bodies are skipped token by token; `fn` cannot
# appear inside a body because it is a keyword and nesting is not
# in the grammar.  Resets src_pos for the real parse.
# ---- struct / enum type tables -------------------------------------
# kind 8 = struct value (var_len = struct index, slots = fields)
# kind 9 = enum value   (var_len = enum index, slots = tag+payload)
# kind 10/11 = &Struct / &mut Struct (var_len = struct index)
lookup_struct:                  # rdi=name -> rax=index or -1
    push rbx
    push r12
    mov rbx, rdi
    xor r12d, r12d
.Lls_loop:
    cmp r12, [struct_count]
    jae .Lls_notfound
    mov rcx, r12
    shl rcx, 6
    lea rdi, [struct_names]
    add rdi, rcx
    mov rsi, rbx
    call str_eq
    test eax, eax
    jnz .Lls_found
    inc r12
    jmp .Lls_loop
.Lls_found:
    mov rax, r12
    jmp .Lls_done
.Lls_notfound:
    mov rax, -1
.Lls_done:
    pop r12
    pop rbx
    ret

lookup_enum:                    # rdi=name -> rax=index or -1
    push rbx
    push r12
    mov rbx, rdi
    xor r12d, r12d
.Lle_loop:
    cmp r12, [enum_count]
    jae .Lle_notfound
    mov rcx, r12
    shl rcx, 6
    lea rdi, [enum_names]
    add rdi, rcx
    mov rsi, rbx
    call str_eq
    test eax, eax
    jnz .Lle_found
    inc r12
    jmp .Lle_loop
.Lle_found:
    mov rax, r12
    jmp .Lle_done
.Lle_notfound:
    mov rax, -1
.Lle_done:
    pop r12
    pop rbx
    ret

find_field:                     # rdi=struct idx, rsi=name -> rax=field/-1
    push rbx
    push r12
    push r13
    mov r13, rdi
    mov rbx, rsi
    xor r12d, r12d
.Lff_loop:
    lea rax, [struct_field_counts]
    cmp r12, [rax+r13*8]
    jae .Lff_notfound
    mov rcx, r13
    shl rcx, 11                  # struct slot = 8 fields x 64 bytes
    mov rax, r12
    shl rax, 6
    add rcx, rax
    lea rdi, [struct_field_names]
    add rdi, rcx
    mov rsi, rbx
    call str_eq
    test eax, eax
    jnz .Lff_found
    inc r12
    jmp .Lff_loop
.Lff_found:
    mov rax, r12
    jmp .Lff_done
.Lff_notfound:
    mov rax, -1
.Lff_done:
    pop r13
    pop r12
    pop rbx
    ret

find_variant:                   # rdi=enum idx, rsi=name -> rax=variant/-1
    push rbx
    push r12
    push r13
    mov r13, rdi
    mov rbx, rsi
    xor r12d, r12d
.Lfv_loop:
    lea rax, [enum_variant_counts]
    cmp r12, [rax+r13*8]
    jae .Lfv_notfound
    mov rcx, r13
    shl rcx, 9
    mov rax, r12
    shl rax, 6
    add rcx, rax
    lea rdi, [enum_variant_names]
    add rdi, rcx
    mov rsi, rbx
    call str_eq
    test eax, eax
    jnz .Lfv_found
    inc r12
    jmp .Lfv_loop
.Lfv_found:
    mov rax, r12
    jmp .Lfv_done
.Lfv_notfound:
    mov rax, -1
.Lfv_done:
    pop r13
    pop r12
    pop rbx
    ret

# parse_struct_decl: 'struct' IDENT '{' (IDENT ':' 'i64' ',')* '}'
# With decl_register=1 (signature scan) the type is recorded; with 0
# (real parse) the declaration is only skipped, already recorded.
parse_struct_decl:
    call advance                # consume 'struct'
    cmp qword ptr [tok_kind], 257
    jne .Lpsd_fail
    lea rdi, [type_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    push -1                     # type index
    cmp qword ptr [decl_register], 0
    je .Lpsd_body
    lea rdi, [type_name]
    call lookup_struct
    cmp rax, 0
    jge .Lpsd_duplicate
    lea rdi, [type_name]
    call lookup_enum
    cmp rax, 0
    jge .Lpsd_duplicate
    cmp qword ptr [struct_count], 16
    jae .Lpsd_too_many
    mov rax, [struct_count]
    mov [rsp], rax
    shl rax, 6
    lea rdi, [struct_names]
    add rdi, rax
    lea rsi, [type_name]
    call copy_name
    inc qword ptr [struct_count]
.Lpsd_body:
    mov edi, '{'
    call expect_kind
    call advance
    push 0                      # field count; stack [count][index]
.Lpsd_loop:
    cmp qword ptr [tok_kind], '}'
    je .Lpsd_done
    cmp qword ptr [tok_kind], 257
    jne .Lpsd_fail
    lea rdi, [field_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov edi, ':'
    call expect_kind
    call advance
    lea rdi, [s_i64]
    call expect_kw
    call advance
    cmp qword ptr [decl_register], 0
    je .Lpsd_counted
    cmp qword ptr [rsp], 32
    jae .Lpsd_too_many
    # duplicate field?  (field table count not stored yet, scan ours)
    push 0                      # scan index
.Lpsd_dup_loop:
    mov rax, [rsp]
    cmp rax, [rsp+8]
    jae .Lpsd_dup_ok
    mov rcx, [rsp+16]           # type index
    shl rcx, 11
    mov rax, [rsp]
    shl rax, 6
    add rcx, rax
    lea rdi, [struct_field_names]
    add rdi, rcx
    lea rsi, [field_name]
    call str_eq
    test eax, eax
    jnz .Lpsd_duplicate
    inc qword ptr [rsp]
    jmp .Lpsd_dup_loop
.Lpsd_dup_ok:
    pop rax
    mov rcx, [rsp+8]
    shl rcx, 11
    mov rax, [rsp]
    shl rax, 6
    add rcx, rax
    lea rdi, [struct_field_names]
    add rdi, rcx
    lea rsi, [field_name]
    call copy_name
.Lpsd_counted:
    inc qword ptr [rsp]
    cmp qword ptr [tok_kind], ','
    jne .Lpsd_loop
    call advance
    jmp .Lpsd_loop
.Lpsd_done:
    call advance                # consume '}'
    cmp qword ptr [rsp], 0
    je .Lpsd_fail               # empty struct not supported yet
    cmp qword ptr [decl_register], 0
    je .Lpsd_ret
    mov rcx, [rsp+8]
    lea rdx, [struct_field_counts]
    mov rax, [rsp]
    mov [rdx+rcx*8], rax
.Lpsd_ret:
    pop rax
    pop rax
    ret
.Lpsd_duplicate:
    lea rdi, [msg_duplicate_type]
    jmp fail
.Lpsd_too_many:
    lea rdi, [msg_too_many_types]
    jmp fail
.Lpsd_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# parse_enum_decl: 'enum' IDENT '{' (IDENT ('(' 'i64' ')')? ',')* '}'
parse_enum_decl:
    call advance                # consume 'enum'
    cmp qword ptr [tok_kind], 257
    jne .Lped_fail
    lea rdi, [type_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    call skip_generic_params
    push -1                     # type index
    cmp qword ptr [decl_register], 0
    je .Lped_body
    lea rdi, [type_name]
    call lookup_enum
    cmp rax, 0
    jge .Lped_duplicate
    lea rdi, [type_name]
    call lookup_struct
    cmp rax, 0
    jge .Lped_duplicate
    cmp qword ptr [enum_count], 16
    jae .Lped_too_many
    mov rax, [enum_count]
    mov [rsp], rax
    shl rax, 6
    lea rdi, [enum_names]
    add rdi, rax
    lea rsi, [type_name]
    call copy_name
    inc qword ptr [enum_count]
.Lped_body:
    mov edi, '{'
    call expect_kind
    call advance
    push 0                      # variant count; stack [count][index]
.Lped_loop:
    cmp qword ptr [tok_kind], '}'
    je .Lped_done
    cmp qword ptr [tok_kind], 257
    jne .Lped_fail
    lea rdi, [field_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    push 0                      # payload flag; stack [pay][count][idx]
    cmp qword ptr [tok_kind], '('
    jne .Lped_no_payload
    call advance
    call parse_type
    mov edi, ')'
    call expect_kind
    call advance
    mov qword ptr [rsp], 1
.Lped_no_payload:
    cmp qword ptr [decl_register], 0
    je .Lped_counted
    cmp qword ptr [rsp+8], 8
    jae .Lped_too_many
    push 0                      # duplicate scan index
.Lped_dup_loop:
    mov rax, [rsp]
    cmp rax, [rsp+16]
    jae .Lped_dup_ok
    mov rcx, [rsp+24]
    shl rcx, 9
    mov rax, [rsp]
    shl rax, 6
    add rcx, rax
    lea rdi, [enum_variant_names]
    add rdi, rcx
    lea rsi, [field_name]
    call str_eq
    test eax, eax
    jnz .Lped_duplicate
    inc qword ptr [rsp]
    jmp .Lped_dup_loop
.Lped_dup_ok:
    pop rax
    mov rcx, [rsp+16]
    shl rcx, 9
    mov rax, [rsp+8]
    shl rax, 6
    add rcx, rax
    lea rdi, [enum_variant_names]
    add rdi, rcx
    lea rsi, [field_name]
    call copy_name
    mov rcx, [rsp+16]
    shl rcx, 3
    add rcx, [rsp+8]
    lea rdx, [enum_variant_payload]
    mov rax, [rsp]
    mov [rdx+rcx*8], rax
.Lped_counted:
    pop rax                     # payload flag
    inc qword ptr [rsp]
    cmp qword ptr [tok_kind], ','
    jne .Lped_loop
    call advance
    jmp .Lped_loop
.Lped_done:
    call advance                # consume '}'
    cmp qword ptr [rsp], 0
    je .Lped_fail
    cmp qword ptr [decl_register], 0
    je .Lped_ret
    mov rcx, [rsp+8]
    lea rdx, [enum_variant_counts]
    mov rax, [rsp]
    mov [rdx+rcx*8], rax
.Lped_ret:
    pop rax
    pop rax
    ret
.Lped_duplicate:
    lea rdi, [msg_duplicate_type]
    jmp fail
.Lped_too_many:
    lea rdi, [msg_too_many_types]
    jmp fail
.Lped_fail:
    lea rdi, [msg_unexpected]
    jmp fail

scan_signatures:
    mov qword ptr [fn_count], 0
    mov qword ptr [struct_count], 0
    mov qword ptr [enum_count], 0
    mov qword ptr [const_count], 0
    # Pass 1: collect struct/enum declarations wherever they appear,
    # so function signatures can use them regardless of order.
    mov qword ptr [decl_register], 1
    mov qword ptr [src_pos], 0
    call advance
.Lss_type_loop:
    cmp qword ptr [tok_kind], 0
    je .Lss_types_done
    lea rdi, [s_kw_struct]
    call tok_is_kw
    test eax, eax
    jnz .Lss_struct_decl
    lea rdi, [s_kw_enum]
    call tok_is_kw
    test eax, eax
    jnz .Lss_enum_decl
    lea rdi, [s_kw_const]
    call tok_is_kw
    test eax, eax
    jnz .Lss_const_decl
    call advance
    jmp .Lss_type_loop
.Lss_const_decl:
    call parse_const_decl
    jmp .Lss_type_loop
.Lss_struct_decl:
    call parse_struct_decl
    jmp .Lss_type_loop
.Lss_enum_decl:
    call parse_enum_decl
    jmp .Lss_type_loop
.Lss_types_done:
    mov qword ptr [decl_register], 0
    mov qword ptr [src_pos], 0
    call advance
.Lss_loop:
    cmp qword ptr [tok_kind], 0
    je .Lss_done
    lea rdi, [s_kw_impl]
    call tok_is_kw
    test eax, eax
    jnz .Lss_impl
    lea rdi, [s_kw_trait]
    call tok_is_kw
    test eax, eax
    jnz .Lss_trait
    cmp qword ptr [tok_kind], '}'
    jne .Lss_fn_check
    mov byte ptr [impl_prefix], 0
.Lss_fn_check:
    lea rdi, [s_kw_fn]
    call tok_is_kw
    test eax, eax
    jz .Lss_skip
    call scan_one_signature
    jmp .Lss_loop
.Lss_skip:
    call advance
    jmp .Lss_loop
.Lss_impl:
    call advance
    cmp qword ptr [tok_kind], 257
    jne .Lss_loop
    lea rdi, [impl_prefix]
    lea rsi, [tok_name]
    call copy_name
    call advance
    lea rdi, [s_kw_for]
    call tok_is_kw
    test eax, eax
    jz .Lss_impl_brace
    call advance
    lea rdi, [impl_prefix]
    lea rsi, [tok_name]
    call copy_name
    call advance
.Lss_impl_brace:
    cmp qword ptr [tok_kind], '{'
    je .Lss_loop
    call advance
    jmp .Lss_impl_brace
.Lss_trait:
    call advance
.Lss_trait_brace:
    cmp qword ptr [tok_kind], '{'
    je .Lss_trait_body
    call advance
    jmp .Lss_trait_brace
.Lss_trait_body:
    push 0
.Lss_trait_loop:
    cmp qword ptr [tok_kind], '{'
    jne .Lss_trait_not_open
    inc qword ptr [rsp]
.Lss_trait_not_open:
    cmp qword ptr [tok_kind], '}'
    jne .Lss_trait_next
    dec qword ptr [rsp]
    cmp qword ptr [rsp], 0
    je .Lss_trait_done
.Lss_trait_next:
    call advance
    jmp .Lss_trait_loop
.Lss_trait_done:
    pop rax
    call advance
    jmp .Lss_loop
.Lss_done:
    lea rdi, [s_main]
    call lookup_fn
    cmp rax, 0
    jl .Lss_no_main
    cmp qword ptr [sig_param_count], 0
    je .Lss_main_ok
    cmp qword ptr [sig_param_count], 2
    jne .Lss_no_main
.Lss_main_ok:
    cmp qword ptr [sig_return_kind], 0
    jne .Lss_no_main
    mov qword ptr [src_pos], 0
    ret
.Lss_no_main:
    lea rdi, [msg_main_missing]
    jmp fail

# apply_impl_prefix: fn_name = impl_prefix + '_' + fn_name if set
apply_impl_prefix:
    cmp byte ptr [impl_prefix], 0
    je .Laip_done
    lea rdi, [tmp_name]
    lea rsi, [fn_name]
    call copy_name
    lea rdi, [fn_name]
    lea rsi, [impl_prefix]
    call copy_name
    lea rcx, [fn_name]
.Lap_len:
    cmp byte ptr [rcx], 0
    je .Lap_us
    inc rcx
    jmp .Lap_len
.Lap_us:
    mov byte ptr [rcx], '_'
    inc rcx
    lea rdx, [tmp_name]
.Lap_copy:
    mov al, [rdx]
    mov [rcx], al
    test al, al
    jz .Laip_done
    inc rcx
    inc rdx
    jmp .Lap_copy
.Laip_done:
    ret

scan_one_signature:
    call advance                # consume 'fn'
    cmp qword ptr [tok_kind], 257
    jne .Lsos_fail
    lea rdi, [fn_name]
    lea rsi, [tok_name]
    call copy_name
    call apply_impl_prefix
    lea rdi, [fn_name]
    call lookup_fn
    cmp rax, 0
    jge .Lsos_duplicate
    cmp qword ptr [fn_count], 256
    jae .Lsos_too_many
    mov rax, [fn_count]
    shl rax, 6
    lea rdi, [fn_names]
    add rdi, rax
    lea rsi, [fn_name]
    call copy_name
    call advance                # consume name
    call skip_generic_params
    mov edi, '('
    call expect_kind
    call advance
    push 0                      # param count
    push 0                      # register slots; stack [regs][count]
    cmp qword ptr [tok_kind], ')'
    je .Lsos_params_done
.Lsos_param_loop:
    lea rdi, [s_kw_mut]
    call tok_is_kw
    test eax, eax
    jz .Lsos_param_name
    call advance
.Lsos_param_name:
    cmp qword ptr [tok_kind], 257
    jne .Lsos_fail
    call advance
    mov edi, ':'
    call expect_kind
    call advance
    call parse_type
    cmp qword ptr [type_kind], 1
    je .Lsos_array_param
    cmp qword ptr [type_kind], 8
    je .Lsos_struct_param
    mov rax, [fn_count]
    imul rax, 16
    add rax, [rsp+8]
    lea rcx, [fn_param_kinds]
    mov rdx, [type_kind]
    mov [rcx+rax*8], rdx
    lea rcx, [fn_param_types]
    mov rdx, [type_len]
    mov [rcx+rax*8], rdx
    inc qword ptr [rsp+8]
    inc qword ptr [rsp]
    cmp qword ptr [type_kind], 4
    je .Lsos_slice_reg
    cmp qword ptr [type_kind], 5
    je .Lsos_slice_reg
    cmp qword ptr [type_kind], 9
    je .Lsos_slice_reg
    cmp qword ptr [type_kind], 15
    jne .Lsos_reg_check
.Lsos_slice_reg:
    inc qword ptr [rsp]         # slice/enum takes a second register
.Lsos_reg_check:
    cmp qword ptr [rsp+8], 16
    ja .Lsos_too_many_args
    cmp qword ptr [rsp], 32
    ja .Lsos_too_many_args
    cmp qword ptr [tok_kind], ','
    jne .Lsos_params_done
    call advance
    jmp .Lsos_param_loop
.Lsos_params_done:
    mov edi, ')'
    call expect_kind
    call advance
    mov edi, 259                # ARROW
    call expect_kind
    call advance
    call parse_type
    cmp qword ptr [type_kind], 0
    je .Lsos_return_ok
    cmp qword ptr [type_kind], 6
    je .Lsos_return_ok
    cmp qword ptr [type_kind], 12
    je .Lsos_return_ok
    cmp qword ptr [type_kind], 13
    je .Lsos_return_ok
    cmp qword ptr [type_kind], 14
    je .Lsos_return_ok
    cmp qword ptr [type_kind], 9
    je .Lsos_return_ok
    cmp qword ptr [type_kind], 7
    jne .Lsos_return_type
.Lsos_return_ok:
    pop rax                     # register slots
    pop rax                     # param count
    mov rcx, [fn_count]
    lea rdx, [fn_param_counts]
    mov [rdx+rcx*8], rax
    lea rdx, [fn_return_kinds]
    mov rax, [type_kind]
    mov [rdx+rcx*8], rax
    inc qword ptr [fn_count]
    ret
.Lsos_duplicate:
    lea rdi, [msg_duplicate_fn]
    jmp fail
.Lsos_too_many:
    lea rdi, [msg_too_many_fns]
    jmp fail
.Lsos_array_param:
    lea rdi, [msg_array_param]
    jmp fail
.Lsos_struct_param:
    lea rdi, [msg_struct_param]
    jmp fail
.Lsos_too_many_args:
    lea rdi, [msg_too_many_args]
    jmp fail
.Lsos_return_type:
    lea rdi, [msg_return_type]
    jmp fail
.Lsos_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# expand_mods: include-style modules.  A line `mod name;` is
# replaced by the contents of name.prr beside the input file.
# Repeated passes (max 8) allow modules to include modules.
expand_mods:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r15, 8                  # passes left
.Lem_pass:
    mov qword ptr [exp_len], 0
    xor r12d, r12d              # src cursor
    xor r13d, r13d              # expanded any mod this pass?
.Lem_line:
    cmp r12, [src_len]
    jae .Lem_pass_done
    # find line end in r14
    mov r14, r12
.Lem_find_eol:
    cmp r14, [src_len]
    jae .Lem_have_line
    lea rax, [src_buf]
    cmp byte ptr [rax+r14], 10
    je .Lem_have_line
    inc r14
    jmp .Lem_find_eol
.Lem_have_line:
    # check for `mod name;` (leading blanks allowed)
    mov rbx, r12
.Lem_skip_blank:
    cmp rbx, r14
    jae .Lem_copy_line
    lea rax, [src_buf]
    movzx eax, byte ptr [rax+rbx]
    cmp al, ' '
    je .Lem_blank
    cmp al, 9
    jne .Lem_check_mod
.Lem_blank:
    inc rbx
    jmp .Lem_skip_blank
.Lem_check_mod:
    lea rax, [src_buf]
    cmp byte ptr [rax+rbx], 'm'
    jne .Lem_copy_line
    cmp byte ptr [rax+rbx+1], 'o'
    jne .Lem_copy_line
    cmp byte ptr [rax+rbx+2], 'd'
    jne .Lem_copy_line
    cmp byte ptr [rax+rbx+3], ' '
    jne .Lem_copy_line
    add rbx, 4
.Lem_skip_blank2:
    cmp rbx, r14
    jae .Lem_mod_syntax
    lea rax, [src_buf]
    cmp byte ptr [rax+rbx], ' '
    jne .Lem_mod_name
    inc rbx
    jmp .Lem_skip_blank2
.Lem_mod_name:
    xor ecx, ecx                # name length
.Lem_name_loop:
    cmp rbx, r14
    jae .Lem_mod_syntax
    lea rax, [src_buf]
    movzx eax, byte ptr [rax+rbx]
    cmp al, ';'
    je .Lem_name_done
    cmp al, ' '
    je .Lem_name_done
    cmp rcx, 63
    jae .Lem_mod_syntax
    lea rdx, [mod_name]
    mov [rdx+rcx], al
    inc rcx
    inc rbx
    jmp .Lem_name_loop
.Lem_name_done:
    test rcx, rcx
    jz .Lem_mod_syntax
    lea rdx, [mod_name]
    mov byte ptr [rdx+rcx], 0
.Lem_skip_blank3:
    cmp rbx, r14
    jae .Lem_mod_syntax
    lea rax, [src_buf]
    cmp byte ptr [rax+rbx], ' '
    jne .Lem_expect_semi
    inc rbx
    jmp .Lem_skip_blank3
.Lem_expect_semi:
    lea rax, [src_buf]
    cmp byte ptr [rax+rbx], ';'
    jne .Lem_mod_syntax
    mov r13, 1
    call lem_splice_module
    lea r12, [r14+1]            # next line
    jmp .Lem_line
.Lem_copy_line:
    # copy src[r12..r14] plus newline into exp_buf
    mov rcx, r14
    sub rcx, r12
    inc rcx                     # include the newline (or EOF pad)
    mov rax, [exp_len]
    add rax, rcx
    cmp rax, 262144
    ja .Lem_too_big
    xor edx, edx
.Lem_copy_loop:
    cmp rdx, rcx
    jae .Lem_copied
    lea rax, [src_buf]
    add rax, r12
    movzx eax, byte ptr [rax+rdx]
    lea r8, [exp_buf]
    add r8, [exp_len]
    mov [r8+rdx], al
    inc rdx
    jmp .Lem_copy_loop
.Lem_copied:
    add [exp_len], rcx
    lea r12, [r14+1]
    jmp .Lem_line
.Lem_pass_done:
    test r13, r13
    jz .Lem_done
    # copy exp_buf back into src_buf
    mov rcx, [exp_len]
    mov [src_len], rcx
    xor edx, edx
.Lem_back_loop:
    cmp rdx, rcx
    jae .Lem_back_done
    lea rax, [exp_buf]
    movzx eax, byte ptr [rax+rdx]
    lea r8, [src_buf]
    mov [r8+rdx], al
    inc rdx
    jmp .Lem_back_loop
.Lem_back_done:
    dec r15
    jnz .Lem_pass
.Lem_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.Lem_mod_syntax:
    lea rdi, [msg_mod_syntax]
    call fail
.Lem_too_big:
    lea rdi, [msg_src_big]
    call fail

# lem_splice_module: append <input-dir>/<mod_name>.prr to exp_buf.
lem_splice_module:
    push rbx
    push r12
    # build path: directory part of in_path (up to last '/')
    mov rsi, [in_path]
    lea rdi, [mod_path]
    xor ecx, ecx                # scan index
    xor edx, edx                # length up to last '/'
.Lem_path_scan:
    movzx eax, byte ptr [rsi+rcx]
    test al, al
    jz .Lem_path_dir
    cmp al, '/'
    jne .Lem_path_next
    lea rdx, [rcx+1]
.Lem_path_next:
    inc rcx
    jmp .Lem_path_scan
.Lem_path_dir:
    xor ecx, ecx
.Lem_path_copy_dir:
    cmp rcx, rdx
    jae .Lem_path_name
    movzx eax, byte ptr [rsi+rcx]
    mov [rdi+rcx], al
    inc rcx
    jmp .Lem_path_copy_dir
.Lem_path_name:
    lea rsi, [mod_name]
    xor edx, edx
.Lem_path_copy_name:
    movzx eax, byte ptr [rsi+rdx]
    test al, al
    jz .Lem_path_ext
    mov [rdi+rcx], al
    inc rcx
    inc rdx
    jmp .Lem_path_copy_name
.Lem_path_ext:
    mov byte ptr [rdi+rcx], '.'
    mov byte ptr [rdi+rcx+1], 'p'
    mov byte ptr [rdi+rcx+2], 'r'
    mov byte ptr [rdi+rcx+3], 'r'
    mov byte ptr [rdi+rcx+4], 0
    # open + read append
    lea rdi, [mod_path]
    xor esi, esi
    xor edx, edx
    mov eax, 2
    syscall
    test rax, rax
    js .Lem_mod_open_fail
    mov rbx, rax                # fd
.Lem_read_loop:
    mov rax, [exp_len]
    cmp rax, 262144
    jae .Lem_too_big2
    mov rdi, rbx
    lea rsi, [exp_buf]
    add rsi, rax
    mov rdx, 262144
    sub rdx, rax
    xor eax, eax
    syscall
    test rax, rax
    js .Lem_mod_open_fail
    jz .Lem_read_done
    add [exp_len], rax
    jmp .Lem_read_loop
.Lem_read_done:
    mov rdi, rbx
    mov eax, 3                  # SYS_close
    syscall
    # ensure a trailing newline separates the spliced file
    mov rax, [exp_len]
    cmp rax, 262144
    jae .Lem_splice_done
    lea rcx, [exp_buf]
    mov byte ptr [rcx+rax], 10
    inc qword ptr [exp_len]
.Lem_splice_done:
    pop r12
    pop rbx
    ret
.Lem_mod_open_fail:
    lea rdi, [msg_mod_open]
    call fail
.Lem_too_big2:
    lea rdi, [msg_src_big]
    call fail

# parse_const_decl: const NAME: scalar = [-]literal;
# Registered during the declaration scan; skipped in the main pass.
# Uses substitute the literal value (no storage).
parse_const_decl:
    call advance                # consume 'const'
    cmp qword ptr [tok_kind], 257
    jne .Lpcd_fail
    lea rdi, [save_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov edi, ':'
    call expect_kind
    call advance
    call parse_type
    cmp qword ptr [type_kind], 0
    je .Lpcd_kind_ok
    cmp qword ptr [type_kind], 12
    je .Lpcd_kind_ok
    cmp qword ptr [type_kind], 13
    je .Lpcd_kind_ok
    cmp qword ptr [type_kind], 14
    jne .Lpcd_fail
.Lpcd_kind_ok:
    push qword ptr [type_kind]
    mov edi, '='
    call expect_kind
    call advance
    push 0                      # sign flag; stack [sign][kind]
    cmp qword ptr [tok_kind], '-'
    jne .Lpcd_value
    mov qword ptr [rsp], 1
    call advance
.Lpcd_value:
    cmp qword ptr [tok_kind], 256
    je .Lpcd_int
    lea rdi, [s_kw_true]
    call tok_is_kw
    test eax, eax
    jnz .Lpcd_true
    lea rdi, [s_kw_false]
    call tok_is_kw
    test eax, eax
    jz .Lpcd_fail
    xor eax, eax
    jmp .Lpcd_have_value
.Lpcd_true:
    mov eax, 1
    jmp .Lpcd_have_value
.Lpcd_int:
    mov rax, [tok_val]
.Lpcd_have_value:
    cmp qword ptr [rsp], 0
    je .Lpcd_positive
    neg rax
.Lpcd_positive:
    push rax                    # [value][sign][kind]
    call advance
    mov edi, ';'
    call expect_kind
    call advance
    cmp qword ptr [decl_register], 0
    je .Lpcd_skip
    lea rdi, [save_name]
    call lookup_const
    cmp rax, 0
    jge .Lpcd_dup
    mov rax, [const_count]
    cmp rax, 64
    jae .Lpcd_fail
    shl rax, 6
    lea rdi, [const_names]
    add rdi, rax
    lea rsi, [save_name]
    call copy_name
    mov rax, [const_count]
    lea rcx, [const_kinds]
    mov rdx, [rsp+16]
    mov [rcx+rax*8], rdx
    lea rcx, [const_values]
    mov rdx, [rsp]
    mov [rcx+rax*8], rdx
    inc qword ptr [const_count]
.Lpcd_skip:
    pop rax
    pop rax
    pop rax
    ret
.Lpcd_dup:
    lea rdi, [msg_dup_const]
    jmp fail
.Lpcd_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# lookup_const(rdi=name) -> rax = index or -1; sets found_const_*
lookup_const:
    push rbx
    push r12
    mov rbx, rdi
    xor r12d, r12d
.Llc_loop:
    cmp r12, [const_count]
    jae .Llc_miss
    mov rax, r12
    shl rax, 6
    lea rsi, [const_names]
    add rsi, rax
    mov rdi, rbx
    call str_eq
    test eax, eax
    jnz .Llc_hit
    inc r12
    jmp .Llc_loop
.Llc_hit:
    lea rcx, [const_kinds]
    mov rax, [rcx+r12*8]
    mov [found_const_kind], rax
    lea rcx, [const_values]
    mov rax, [rcx+r12*8]
    mov [found_const_value], rax
    mov rax, r12
    pop r12
    pop rbx
    ret
.Llc_miss:
    mov rax, -1
    pop r12
    pop rbx
    ret

parse_program:
    mov qword ptr [label_counter], 0
    mov qword ptr [temp_depth], 0
    call scan_signatures
    call advance
    lea rdi, [s_text]
    call out_s
.Lpp_loop:
    cmp qword ptr [tok_kind], 0
    je .Lpp_done
    lea rdi, [s_kw_struct]
    call tok_is_kw
    test eax, eax
    jnz .Lpp_struct_decl
    lea rdi, [s_kw_enum]
    call tok_is_kw
    test eax, eax
    jnz .Lpp_enum_decl
    lea rdi, [s_kw_const]
    call tok_is_kw
    test eax, eax
    jnz .Lpp_const_decl
    lea rdi, [s_kw_impl]
    call tok_is_kw
    test eax, eax
    jnz .Lpp_impl
    lea rdi, [s_kw_trait]
    call tok_is_kw
    test eax, eax
    jnz .Lpp_trait
    call parse_fn
    jmp .Lpp_loop
.Lpp_struct_decl:
    call parse_struct_decl      # already recorded in the scan
    jmp .Lpp_loop
.Lpp_enum_decl:
    call parse_enum_decl
    jmp .Lpp_loop
.Lpp_const_decl:
    call parse_const_decl
    jmp .Lpp_loop
.Lpp_impl:
    call advance
    lea rdi, [impl_prefix]
    lea rsi, [tok_name]
    call copy_name
    call advance
    lea rdi, [s_kw_for]
    call tok_is_kw
    test eax, eax
    jz .Lpp_impl_brace
    call advance
    lea rdi, [impl_prefix]
    lea rsi, [tok_name]
    call copy_name
    call advance
.Lpp_impl_brace:
    mov edi, '{'
    call expect_kind
    call advance
.Lpp_impl_loop:
    cmp qword ptr [tok_kind], '}'
    je .Lpp_impl_done
    call parse_fn
    jmp .Lpp_impl_loop
.Lpp_impl_done:
    call advance
    mov byte ptr [impl_prefix], 0
    jmp .Lpp_loop
.Lpp_trait:
    call advance
.Lpp_trait_brace:
    cmp qword ptr [tok_kind], '{'
    je .Lpp_trait_body
    call advance
    jmp .Lpp_trait_brace
.Lpp_trait_body:
    push 0
.Lpp_trait_loop:
    cmp qword ptr [tok_kind], '{'
    jne .Lpp_trait_not_open
    inc qword ptr [rsp]
.Lpp_trait_not_open:
    cmp qword ptr [tok_kind], '}'
    jne .Lpp_trait_next
    dec qword ptr [rsp]
    cmp qword ptr [rsp], 0
    je .Lpp_trait_done
.Lpp_trait_next:
    call advance
    jmp .Lpp_trait_loop
.Lpp_trait_done:
    pop rax
    call advance
    jmp .Lpp_loop
.Lpp_done:
    call emit_string_pool
    lea rdi, [s_gnu_stack]      # no executable-stack warning from ld
    call out_s
    ret

# emit_string_pool: .rodata bytes for every string literal seen.
emit_string_pool:
    cmp qword ptr [str_count], 0
    je .Lesp_done
    lea rdi, [s_rodata]
    call out_s
    mov qword ptr [tmp_i], 0
.Lesp_entry:
    mov rax, [tmp_i]
    cmp rax, [str_count]
    jae .Lesp_done
    lea rdi, [s_str_label]
    call out_s
    mov rdi, [tmp_i]
    call out_int
    lea rdi, [s_str_colon]
    call out_s
    mov rax, [tmp_i]
    lea rcx, [str_lens]
    cmp qword ptr [rcx+rax*8], 0
    jne .Lesp_bytes
    xor edi, edi                # empty string still needs a label byte
    call out_int
    jmp .Lesp_entry_done
.Lesp_bytes:
    mov qword ptr [tmp_off], 0
.Lesp_byte:
    mov rax, [tmp_i]
    lea rcx, [str_lens]
    mov rax, [rcx+rax*8]
    cmp [tmp_off], rax
    jae .Lesp_entry_done
    cmp qword ptr [tmp_off], 0
    je .Lesp_no_comma
    lea rdi, [s_comma]
    call out_s
.Lesp_no_comma:
    mov rax, [tmp_i]
    lea rcx, [str_offsets]
    mov rax, [rcx+rax*8]
    add rax, [tmp_off]
    lea rcx, [str_pool]
    movzx edi, byte ptr [rcx+rax]
    call out_int
    inc qword ptr [tmp_off]
    jmp .Lesp_byte
.Lesp_entry_done:
    lea rdi, [s_newline]
    call out_s
    inc qword ptr [tmp_i]
    jmp .Lesp_entry
.Lesp_done:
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
    call apply_impl_prefix
    call advance                # consume name
    call skip_generic_params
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
    lea rdi, [s_prologue]       # push rbp / mov rbp,rsp / sub $<exact>
    call out_s
    mov rax, [out_len]
    mov [frame_patch_pos], rax  # 20 placeholder digits, patched later
    lea rdi, [s_prologue_digits]
    call out_s
    lea rdi, [s_prologue_suf]
    call out_s
    mov qword ptr [var_count], 0
    mov qword ptr [frame_slots], 0
    mov qword ptr [max_frame_slots], 0
    mov qword ptr [depth], 0
    mov qword ptr [param_idx], 0
    mov qword ptr [loop_depth], 0
    cmp qword ptr [tok_kind], ')'
    je .Lpf_params_done
.Lpf_param_loop:
    mov qword ptr [param_mut], 0
    lea rdi, [s_kw_mut]
    call tok_is_kw
    test eax, eax
    jz .Lpf_param_name
    mov qword ptr [param_mut], 1
    call advance
.Lpf_param_name:
    cmp qword ptr [tok_kind], 257
    jne .Lpf_fail
    lea rdi, [save_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov edi, ':'
    call expect_kind
    call advance
    call parse_type
    cmp qword ptr [type_kind], 1
    je .Lpf_array_param
    cmp qword ptr [type_kind], 8
    je .Lpf_struct_param
    lea rdi, [save_name]
    call lookup_var
    cmp qword ptr [found], 0
    jne .Lpf_dup_param
    lea rdi, [save_name]
    mov rsi, [param_mut]
    mov rdx, [type_kind]
    mov rcx, [type_len]
    xor r8d, r8d                # allocate the slot(s) here
    call register_var           # rax = this param's offset
    push rax                    # offset survives emit calls
    mov rdi, rax
    mov rsi, [param_idx]
    call emit_store_arg
    inc qword ptr [param_idx]
    cmp qword ptr [type_kind], 4
    je .Lpf_slice_param
    cmp qword ptr [type_kind], 5
    je .Lpf_slice_param
    cmp qword ptr [type_kind], 9
    je .Lpf_slice_param
    cmp qword ptr [type_kind], 15
    jne .Lpf_param_stored
.Lpf_slice_param:
    mov rdi, [rsp]
    sub rdi, 8                  # slice length slot
    mov rsi, [param_idx]
    call emit_store_arg
    inc qword ptr [param_idx]
.Lpf_param_stored:
    pop rax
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
    call parse_type
    cmp qword ptr [type_kind], 0
    je .Lpf_return_ok
    cmp qword ptr [type_kind], 6
    je .Lpf_return_ok
    cmp qword ptr [type_kind], 12
    je .Lpf_return_ok
    cmp qword ptr [type_kind], 13
    je .Lpf_return_ok
    cmp qword ptr [type_kind], 14
    je .Lpf_return_ok
    cmp qword ptr [type_kind], 9
    je .Lpf_return_ok
    cmp qword ptr [type_kind], 7
    jne .Lpf_return_type
.Lpf_return_ok:
    mov rax, [type_kind]
    mov [fn_return_kind], rax
    mov rax, [type_len]
    mov [fn_return_type], rax
    mov qword ptr [unsafe_depth], 0
    call parse_block
    call patch_frame_size
    lea rdi, [s_fallthrough]    # xor eax,eax / leave / ret
    call out_s
    ret

# patch_frame_size: write align16(max_frame_slots*8) into the 20
# placeholder digits of this function's prologue (right-aligned).
patch_frame_size:
    mov rax, [max_frame_slots]
    shl rax, 3
    add rax, 15
    and rax, -16
    lea rcx, [out_buf]
    add rcx, [frame_patch_pos]
    add rcx, 19                 # last digit position
.Lpfs_digit:
    xor edx, edx
    mov r8, 10
    div r8                      # rax = quotient, rdx = remainder
    add dl, '0'
    mov [rcx], dl
    dec rcx
    test rax, rax
    jnz .Lpfs_digit
    ret
.Lpf_array_param:
    lea rdi, [msg_array_param]
    jmp fail
.Lpf_struct_param:
    lea rdi, [msg_struct_param]
    jmp fail
.Lpf_return_type:
    lea rdi, [msg_return_type]
    jmp fail
.Lpf_dup_param:
    lea rdi, [msg_duplicate_param]
    jmp fail
.Lpf_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# emit_defers(rdi=from_count): call deferred fns newest-first
# down to from_count, each with &mut var in rdi.
emit_defers:
    push rbx
    mov rbx, rdi
.Led_loop:
    cmp qword ptr [defer_count], rbx
    jbe .Led_done
    dec qword ptr [defer_count]
    lea rdi, [s_lea_neg]
    call out_s
    mov rax, [defer_count]
    lea rcx, [defer_offs]
    mov rdi, [rcx+rax*8]
    call out_int
    lea rdi, [s_lea_rdi]
    call out_s
    lea rdi, [s_call_pirba]
    call out_s
    mov rax, [defer_count]
    shl rax, 6
    lea rdi, [defer_names]
    add rdi, rax
    call out_s
    lea rdi, [s_nl]
    call out_s
    jmp .Led_loop
.Led_done:
    pop rbx
    ret

# parse_block: '{' stmt* '}' with lexical scope.  Variables declared
# inside stop existing at the closing brace (the scope snapshot of
# var_count + frame_slots is restored).
parse_block:
    mov edi, '{'
    call expect_kind
    call advance
    push qword ptr [var_count]  # scope snapshot, restored at '}'
    push qword ptr [frame_slots]
    push qword ptr [defer_count]
.Lpb_loop:
    cmp qword ptr [tok_kind], '}'
    je .Lpb_done
    cmp qword ptr [tok_kind], 0
    je .Lpb_fail
    call parse_stmt
    jmp .Lpb_loop
.Lpb_done:
    call advance
    # Release borrows owned by variables leaving this scope,
    # newest first.  A moved &mut releases through its new owner.
    mov rax, [var_count]
    mov [scope_i], rax
.Lpb_release_loop:
    mov rax, [scope_i]
    cmp rax, [rsp+16]           # saved var_count
    jbe .Lpb_released
    dec rax
    mov [scope_i], rax
    lea rcx, [var_moved]
    cmp qword ptr [rcx+rax*8], 0
    jne .Lpb_release_loop
    lea rcx, [var_borrow_origin]
    mov rdi, [rcx+rax*8]
    lea rcx, [var_borrow_mode]
    mov rsi, [rcx+rax*8]
    call release_borrow
    jmp .Lpb_release_loop
.Lpb_released:
    pop rdi
    call emit_defers
    pop rax
    mov [frame_slots], rax
    call note_frame_slots
    pop rax
    mov [var_count], rax
    ret
.Lpb_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# parse_array_literal: current token is '['; let_len / let_base are
# set and the frame slots are reserved.  Stores each element as it
# parses.  List form [a, b, c] (trailing comma allowed) or repeat
# form [value; N] (value evaluated once, stored to every element).
parse_array_literal:
    call advance                # consume '['
    cmp qword ptr [tok_kind], ']'
    je .Lpal_empty
    call parse_expr             # first element / repeat value
    call check_i64_expr
    cmp qword ptr [tok_kind], ';'
    je .Lpal_repeat
    mov rdi, [let_base]         # element 0
    call emit_store_rax
    push 1                      # element count so far
.Lpal_list_loop:
    cmp qword ptr [tok_kind], ','
    jne .Lpal_list_done
    call advance
    cmp qword ptr [tok_kind], ']'
    je .Lpal_list_done          # trailing comma
    call parse_expr
    call check_i64_expr
    mov rax, [rsp]
    cmp rax, [let_len]
    jae .Lpal_len_mismatch
    shl rax, 3
    mov rdi, [let_base]
    sub rdi, rax                # element count offset
    call emit_store_rax
    inc qword ptr [rsp]
    jmp .Lpal_list_loop
.Lpal_list_done:
    mov edi, ']'
    call expect_kind
    call advance
    pop rax
    cmp rax, [let_len]
    jne .Lpal_len_mismatch
    ret
.Lpal_empty:
    call advance
    cmp qword ptr [let_len], 0
    jne .Lpal_len_mismatch
    ret
.Lpal_repeat:
    call advance                # consume ';'
    cmp qword ptr [tok_kind], 256
    jne .Lpal_fail
    mov rax, [tok_val]
    cmp rax, [let_len]
    jne .Lpal_len_mismatch
    call advance
    mov edi, ']'
    call expect_kind
    call advance
    push 0                      # element index; value stays in
.Lpal_repeat_loop:              # the emitted program's rax
    mov rax, [rsp]
    cmp rax, [let_len]
    jae .Lpal_repeat_done
    shl rax, 3
    mov rdi, [let_base]
    sub rdi, rax
    call emit_store_rax
    inc qword ptr [rsp]
    jmp .Lpal_repeat_loop
.Lpal_repeat_done:
    pop rax
    ret
.Lpal_len_mismatch:
    lea rdi, [msg_array_len]
    jmp fail
.Lpal_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# parse_stmt wraps one statement: temporary borrows created inside
# it (call arguments already released by parse_call, *&x, ...) end
# when the statement ends.
parse_stmt:
    push qword ptr [temp_depth]
    call parse_stmt_inner
    pop rdi
    call release_temps
    ret

parse_stmt_inner:
    cmp qword ptr [tok_kind], '{'
    je parse_block              # nested block = nested scope
    cmp qword ptr [tok_kind], ';'
    je .Lps_empty
    cmp qword ptr [tok_kind], '*'
    je .Lps_deref_assign
    cmp qword ptr [tok_kind], 257
    je .Lps_ident              # assignment or call statement
    cmp qword ptr [tok_kind], 258
    jne .Lps_fail
    lea rdi, [s_kw_unsafe]
    call tok_is_kw
    test eax, eax
    jnz .Lps_unsafe
    lea rdi, [s_kw_let]
    call tok_is_kw
    test eax, eax
    jnz .Lps_let
    lea rdi, [s_kw_defer]
    call tok_is_kw
    test eax, eax
    jnz .Lps_defer
    lea rdi, [s_kw_return]
    call tok_is_kw
    test eax, eax
    jnz .Lps_return
    lea rdi, [s_kw_if]
    call tok_is_kw
    test eax, eax
    jnz parse_if
    lea rdi, [s_kw_while]
    call tok_is_kw
    test eax, eax
    jnz parse_while
    lea rdi, [s_kw_loop]
    call tok_is_kw
    test eax, eax
    jnz parse_loop
    lea rdi, [s_kw_for]
    call tok_is_kw
    test eax, eax
    jnz parse_for
    lea rdi, [s_kw_break]
    call tok_is_kw
    test eax, eax
    jnz .Lps_break
    lea rdi, [s_kw_continue]
    call tok_is_kw
    test eax, eax
    jnz .Lps_continue
    jmp .Lps_fail
.Lps_empty:
    call advance
    ret
.Lps_unsafe:
    call advance                # consume 'unsafe'
    inc qword ptr [unsafe_depth]
    call parse_block
    dec qword ptr [unsafe_depth]
    ret
.Lps_let:
    call advance
    mov qword ptr [let_mut], 0
    lea rdi, [s_kw_mut]
    call tok_is_kw
    test eax, eax
    jz .Lps_let_name
    mov qword ptr [let_mut], 1
    call advance
.Lps_let_name:
    cmp qword ptr [tok_kind], 257
    jne .Lps_fail
    lea rdi, [let_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov edi, ':'
    call expect_kind
    call advance
    call parse_type
    mov rax, [type_kind]
    mov [let_kind], rax
    mov rax, [type_len]
    mov [let_len], rax
    mov edi, '='
    call expect_kind
    call advance
    cmp qword ptr [let_kind], 0
    je .Lps_let_scalar_init
    cmp qword ptr [let_kind], 12
    je .Lps_let_scalar_init
    cmp qword ptr [let_kind], 13
    je .Lps_let_scalar_init
    cmp qword ptr [let_kind], 14
    je .Lps_let_scalar_init
    cmp qword ptr [let_kind], 1
    je .Lps_let_array_init
    cmp qword ptr [let_kind], 8
    je .Lps_let_struct_init
    cmp qword ptr [let_kind], 9
    je .Lps_let_enum_init
    # Reference / slice binding: the borrow is owned by this
    # variable and released when its scope ends.  Raw pointers
    # own no borrow; dereferencing them needs unsafe.
    cmp qword ptr [let_kind], 6
    je .Lps_let_ptr_init
    cmp qword ptr [let_kind], 7
    je .Lps_let_ptr_init
    mov rax, [let_len]
    mov [ref_expected_type], rax
    mov rdi, [let_kind]
    mov esi, 1                  # let-owned borrow context
    call parse_ref_expr
    jmp .Lps_let_ref_register
.Lps_let_ptr_init:
    mov rdi, [let_kind]
    call parse_ptr_expr
.Lps_let_ref_register:
    push qword ptr [expr_origin]
    push qword ptr [expr_mode]  # stack: [mode][origin]
    lea rdi, [let_name]
    mov rsi, [let_mut]
    mov rdx, [let_kind]
    mov rcx, [let_len]
    xor r8d, r8d
    call register_var           # in scope only AFTER its initializer
    mov rcx, [var_count]
    dec rcx
    lea rdx, [var_borrow_origin]
    mov r8, [rsp+8]
    mov [rdx+rcx*8], r8
    lea rdx, [var_borrow_mode]
    mov r8, [rsp]
    mov [rdx+rcx*8], r8
    push rax                    # offset; stack: [off][mode][origin]
    mov rdi, rax
    call emit_store_rax         # pointer slot
    cmp qword ptr [let_kind], 4
    je .Lps_let_slice_store
    cmp qword ptr [let_kind], 5
    je .Lps_let_slice_store
    cmp qword ptr [let_kind], 15
    jne .Lps_let_ref_stored
.Lps_let_slice_store:
    mov rdi, [rsp]
    sub rdi, 8                  # slice length slot
    call emit_store_rdx
.Lps_let_ref_stored:
    pop rax
    pop rax
    pop rax
    jmp .Lps_let_semi
.Lps_let_struct_init:
    call parse_struct_let
    jmp .Lps_let_semi
.Lps_let_enum_init:
    call parse_enum_let
    jmp .Lps_let_semi
.Lps_let_scalar_init:
    call parse_expr
    mov rdi, [let_kind]
    call check_scalar_coerce
    lea rdi, [let_name]
    mov rsi, [let_mut]
    mov rdx, [let_kind]
    mov ecx, 1
    xor r8d, r8d
    call register_var           # in scope only AFTER its initializer
    mov rdi, rax
    call emit_store_rax
    jmp .Lps_let_semi
.Lps_let_kind_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lps_let_array_init:
    cmp qword ptr [tok_kind], '['
    jne .Lps_array_literal
    mov rax, [frame_slots]      # reserve the array's frame slots,
    add rax, [let_len]          # but register the name only after
    cmp rax, 256
    ja .Lps_frame_full
    mov [frame_slots], rax
    call note_frame_slots
    shl rax, 3
    mov [let_base], rax         # offset of element 0
    call parse_array_literal
    lea rdi, [let_name]
    mov rsi, [let_mut]
    mov edx, 1
    mov rcx, [let_len]
    mov r8, [let_base]
    call register_var
.Lps_let_semi:
    mov edi, ';'
    call expect_kind
    call advance
    ret
.Lps_array_too_large:
    lea rdi, [msg_array_too_large]
    jmp fail
.Lps_array_literal:
    lea rdi, [msg_array_literal]
    jmp fail
.Lps_frame_full:
    lea rdi, [msg_frame_full]
    jmp fail
.Lps_defer:
    call advance
    cmp qword ptr [tok_kind], 257
    jne .Lps_fail
    mov rax, [defer_count]
    shl rax, 6
    lea rdi, [defer_names]
    add rdi, rax
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov edi, '('
    call expect_kind
    call advance
    mov edi, '&'
    call expect_kind
    call advance
    lea rdi, [s_kw_mut]
    call tok_is_kw
    test eax, eax
    jz .Lps_defer_var
    call advance
.Lps_defer_var:
    cmp qword ptr [tok_kind], 257
    jne .Lps_fail
    lea rdi, [tok_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lps_fail
    mov rcx, [defer_count]
    lea rdx, [defer_offs]
    mov [rdx+rcx*8], rax
    inc qword ptr [defer_count]
    call advance
    mov edi, ')'
    call expect_kind
    call advance
    mov edi, ';'
    call expect_kind
    call advance
    ret
.Lps_return:
    call advance
    cmp qword ptr [fn_return_kind], 0
    je .Lps_return_scalar
    cmp qword ptr [fn_return_kind], 12
    je .Lps_return_scalar
    cmp qword ptr [fn_return_kind], 13
    je .Lps_return_scalar
    cmp qword ptr [fn_return_kind], 14
    je .Lps_return_scalar
    cmp qword ptr [fn_return_kind], 9
    jne .Lps_return_ptr
    mov rdi, [fn_return_type]
    call parse_enum_value
    jmp .Lps_return_emit
.Lps_return_scalar:
    call parse_expr
    mov rdi, [fn_return_kind]
    call check_scalar_coerce
    jmp .Lps_return_emit
.Lps_return_ptr:
    mov rdi, [fn_return_kind]
    call parse_ptr_expr
.Lps_return_emit:
    lea rdi, [s_push_rax]
    call out_s
    lea rdi, [s_push_rdx]
    call out_s
    xor edi, edi
    call emit_defers
    lea rdi, [s_pop_rdx]
    call out_s
    lea rdi, [s_pop_rax]
    call out_s
    lea rdi, [s_leave_ret]
    call out_s
    mov edi, ';'
    call expect_kind
    call advance
    ret
.Lps_break:
    cmp qword ptr [loop_depth], 0
    je .Lps_break_outside
    call advance
    mov edi, ';'
    call expect_kind
    call advance
    mov rax, [loop_depth]
    dec rax
    lea rcx, [loop_ends]
    mov rsi, [rcx+rax*8]
    lea rdi, [s_jmp_label]
    call emit_jump
    ret
.Lps_continue:
    cmp qword ptr [loop_depth], 0
    je .Lps_continue_outside
    call advance
    mov edi, ';'
    call expect_kind
    call advance
    mov rax, [loop_depth]
    dec rax
    lea rcx, [loop_starts]
    mov rsi, [rcx+rax*8]
    lea rdi, [s_jmp_label]
    call emit_jump
    ret
.Lps_break_outside:
    lea rdi, [msg_break_outside]
    jmp fail
.Lps_continue_outside:
    lea rdi, [msg_continue_outside]
    jmp fail
.Lps_ident:
    lea rdi, [assign_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    cmp qword ptr [tok_kind], '('
    je .Lps_call_stmt
    cmp qword ptr [tok_kind], '['
    je .Lps_index_assign
    cmp qword ptr [tok_kind], '.'
    je .Lps_field_assign
    mov rax, [tok_kind]
    cmp rax, '='
    je .Lps_assign
    cmp rax, 266                # '+='
    jb .Lps_fail
    cmp rax, 270                # '%='
    ja .Lps_fail
.Lps_assign:
    push qword ptr [tok_kind]   # assignment operator
    lea rdi, [assign_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lps_undefined
    cmp qword ptr [found_kind], 1
    je .Lps_array_assign
    cmp qword ptr [found_kind], 8
    je .Lps_struct_assign
    cmp qword ptr [found_kind], 9
    je .Lps_enum_assign
    cmp qword ptr [found_kind], 6
    je .Lps_ptr_assign
    cmp qword ptr [found_kind], 7
    je .Lps_ptr_assign
    cmp qword ptr [found_kind], 0
    je .Lps_scalar_assign
    cmp qword ptr [found_kind], 12
    je .Lps_scalar_assign
    cmp qword ptr [found_kind], 13
    je .Lps_scalar_assign
    cmp qword ptr [found_kind], 14
    jne .Lps_ref_assign
.Lps_scalar_assign:
    cmp qword ptr [found_mut], 0
    je .Lps_immutable
    push rax                    # variable offset
    push qword ptr [found_index] # stack: [index][off][op]
    cmp qword ptr [rsp+16], '='
    je .Lps_assign_plain
    mov rdi, [rsp]
    call check_read_place       # compound reads the old value
    mov rdi, [rsp+8]            # compound: load old value, push it,
    call emit_mov_var           # then evaluate the right-hand side
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
.Lps_assign_plain:
    call advance                # consume the assignment operator
    call parse_expr
    lea rdi, [assign_name]      # kind check: plain assign needs the
    call lookup_var             # same kind; compound is i64 only
    cmp qword ptr [found_kind], 12
    je .Lps_assign_bool
    mov rdi, [found_kind]
    call check_scalar_coerce    # plain and compound alike
    jmp .Lps_assign_checked
.Lps_assign_bool:
    cmp qword ptr [rsp+16], '='
    jne .Lps_let_kind_mismatch
    mov rdi, [found_kind]
    call check_scalar_coerce
.Lps_assign_checked:
    mov rdi, [rsp]
    call check_write_place      # RHS may have borrowed the target
    cmp qword ptr [rsp+16], '='
    je .Lps_assign_store
    lea rdi, [s_mov_pop]        # rcx = rhs, rax = old value
    call out_s
    dec qword ptr [depth]
    mov rax, [rsp+16]
    cmp rax, 266
    je .Lps_assign_add
    cmp rax, 267
    je .Lps_assign_sub
    cmp rax, 268
    je .Lps_assign_mul
    cmp rax, 269
    je .Lps_assign_div
    lea rdi, [s_mod]
    jmp .Lps_assign_emit
.Lps_assign_add:
    lea rdi, [s_add]
    jmp .Lps_assign_emit
.Lps_assign_sub:
    lea rdi, [s_sub]
    jmp .Lps_assign_emit
.Lps_assign_mul:
    lea rdi, [s_imul]
    jmp .Lps_assign_emit
.Lps_assign_div:
    lea rdi, [s_div]
.Lps_assign_emit:
    call out_s
    cmp qword ptr [found_kind], 13
    jne .Lps_assign_store
    call emit_u8_check
.Lps_assign_store:
    pop rax                     # variable index
    pop rdi                     # variable offset
    call emit_store_rax
    pop rax                     # discard the operator
    mov edi, ';'
    call expect_kind
    call advance
    ret
.Lps_struct_assign:             # p = Point { ... } / p = q; op on stack
    cmp qword ptr [rsp], '='
    jne .Lps_fail
    cmp qword ptr [found_mut], 0
    je .Lps_immutable
    push rax                    # target offset
    push qword ptr [found_index]
    push qword ptr [found_len]  # struct type
    push qword ptr [var_count]
    push qword ptr [frame_slots]
    push qword ptr [let_kind]
    push qword ptr [let_len]
    push qword ptr [let_mut]
    # stack: [let_mut][let_len][let_kind][slots][vars][type][index][off][op]
    lea rdi, [let_name]
    lea rsi, [assign_name]
    call copy_name
    mov qword ptr [let_mut], 0
    mov qword ptr [let_kind], 8
    mov rax, [rsp+40]
    mov [let_len], rax
    call advance                # consume '='
    call parse_struct_let       # temporary shadow binding holds RHS
    lea rdi, [assign_name]
    call lookup_var
    push rax                    # temp base; target off now at rsp+64
    mov rdi, [rsp+56]           # target index
    call check_write_place
    push 0                      # field counter
.Lps_sa_copy:
    lea rax, [struct_field_counts]
    mov rcx, [rsp+56]
    mov rax, [rax+rcx*8]
    cmp [rsp], rax
    jae .Lps_sa_done
    mov rdi, [rsp+8]
    mov rax, [rsp]
    shl rax, 3
    sub rdi, rax
    call emit_mov_var
    mov rdi, [rsp+72]
    mov rax, [rsp]
    shl rax, 3
    sub rdi, rax
    call emit_store_rax
    inc qword ptr [rsp]
    jmp .Lps_sa_copy
.Lps_sa_done:
    pop rax                     # counter
    pop rax                     # temp base
    pop rax
    mov [let_mut], rax
    pop rax
    mov [let_len], rax
    pop rax
    mov [let_kind], rax
    pop rax
    mov [frame_slots], rax
    call note_frame_slots
    pop rax
    mov [var_count], rax
    pop rax                     # type
    pop rax                     # index
    pop rax                     # offset
    pop rax                     # operator
    mov edi, ';'
    call expect_kind
    call advance
    ret
.Lps_enum_assign:               # s = Shape::Circle(1) / s = t; op on stack
    cmp qword ptr [rsp], '='
    jne .Lps_fail
    cmp qword ptr [found_mut], 0
    je .Lps_immutable
    push rax
    push qword ptr [found_index]
    push qword ptr [found_len]
    push qword ptr [var_count]
    push qword ptr [frame_slots]
    push qword ptr [let_kind]
    push qword ptr [let_len]
    push qword ptr [let_mut]
    lea rdi, [let_name]
    lea rsi, [assign_name]
    call copy_name
    mov qword ptr [let_mut], 0
    mov qword ptr [let_kind], 9
    mov rax, [rsp+40]
    mov [let_len], rax
    call advance
    call parse_enum_let
    lea rdi, [assign_name]
    call lookup_var
    push rax                    # temp base; target off at rsp+64
    mov rdi, [rsp+56]
    call check_write_place
    mov rdi, [rsp]
    call emit_mov_var           # tag
    mov rdi, [rsp+64]
    call emit_store_rax
    mov rdi, [rsp]
    sub rdi, 8
    call emit_mov_var           # payload
    mov rdi, [rsp+64]
    sub rdi, 8
    call emit_store_rax
    pop rax
    pop rax
    mov [let_mut], rax
    pop rax
    mov [let_len], rax
    pop rax
    mov [let_kind], rax
    pop rax
    mov [frame_slots], rax
    call note_frame_slots
    pop rax
    mov [var_count], rax
    pop rax
    pop rax
    pop rax
    pop rax
    mov edi, ';'
    call expect_kind
    call advance
    ret
.Lps_field_assign:              # p.x = expr / r.x += expr
    lea rdi, [assign_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lps_undefined
    cmp qword ptr [found_kind], 8
    je .Lps_fa_kind_ok
    cmp qword ptr [found_kind], 10
    je .Lps_fa_shared
    cmp qword ptr [found_kind], 11
    jne .Lps_fail
.Lps_fa_kind_ok:
    push rax                    # base / ptr-slot offset
    push qword ptr [found_kind]
    push qword ptr [found_len]  # struct type
    push qword ptr [found_index]
    push qword ptr [found_mut]  # [mut][index][type][kind][off]
    call advance                # consume '.'
    cmp qword ptr [tok_kind], 257
    jne .Lps_fail
    lea rdi, [field_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov rdi, [rsp+16]
    lea rsi, [field_name]
    call find_field
    cmp rax, 0
    jl .Lps_unknown_field
    push rax                    # field; [field][mut][index][type][kind][off]
    mov rax, [tok_kind]
    cmp rax, '='
    je .Lps_fa_op_ok
    cmp rax, 266
    jb .Lps_fail
    cmp rax, 270
    ja .Lps_fail
.Lps_fa_op_ok:
    push qword ptr [tok_kind]   # [op][field][mut][index][type][kind][off]
    cmp qword ptr [rsp+40], 8
    jne .Lps_fa_ref_check
    cmp qword ptr [rsp+16], 0
    je .Lps_immutable
    jmp .Lps_fa_checked
.Lps_fa_ref_check:
    mov rdi, [rsp+24]
    mov rsi, [rsp+40]
    call check_ref_use
.Lps_fa_checked:
    cmp qword ptr [rsp], '='
    je .Lps_fa_plain
    # compound: load old field value and push it
    cmp qword ptr [rsp+40], 8
    jne .Lps_fa_old_ref
    mov rdi, [rsp+24]
    call check_read_place
    mov rdi, [rsp+48]
    mov rax, [rsp+8]
    shl rax, 3
    sub rdi, rax
    call emit_mov_var
    jmp .Lps_fa_old_done
.Lps_fa_old_ref:
    mov rdi, [rsp+48]
    call emit_mov_var           # struct pointer
    lea rdi, [s_field_load_pre]
    call out_s
    mov rdi, [rsp+8]
    shl rdi, 3
    call out_int
    lea rdi, [s_field_load_suf]
    call out_s
.Lps_fa_old_done:
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
.Lps_fa_plain:
    call advance                # consume assignment operator
    call parse_expr             # RHS -> rax
    call check_i64_expr
    cmp qword ptr [rsp+40], 8
    jne .Lps_fa_write_ref
    mov rdi, [rsp+24]
    call check_write_place
    jmp .Lps_fa_combine
.Lps_fa_write_ref:
    mov rdi, [rsp+24]
    mov rsi, [rsp+40]
    call check_ref_use
.Lps_fa_combine:
    cmp qword ptr [rsp], '='
    je .Lps_fa_store
    lea rdi, [s_mov_pop]        # rcx = rhs, rax = old value
    call out_s
    dec qword ptr [depth]
    mov rax, [rsp]
    cmp rax, 266
    je .Lps_fa_add
    cmp rax, 267
    je .Lps_fa_sub
    cmp rax, 268
    je .Lps_fa_mul
    cmp rax, 269
    je .Lps_fa_div
    lea rdi, [s_mod]
    jmp .Lps_fa_emit
.Lps_fa_add:
    lea rdi, [s_add]
    jmp .Lps_fa_emit
.Lps_fa_sub:
    lea rdi, [s_sub]
    jmp .Lps_fa_emit
.Lps_fa_mul:
    lea rdi, [s_imul]
    jmp .Lps_fa_emit
.Lps_fa_div:
    lea rdi, [s_div]
.Lps_fa_emit:
    call out_s
.Lps_fa_store:
    cmp qword ptr [rsp+40], 8
    jne .Lps_fa_store_ref
    mov rdi, [rsp+48]
    mov rax, [rsp+8]
    shl rax, 3
    sub rdi, rax
    call emit_store_rax
    jmp .Lps_fa_done
.Lps_fa_store_ref:
    lea rdi, [s_push_rax]       # keep value while loading pointer
    call out_s
    inc qword ptr [depth]
    mov rdi, [rsp+48]
    call emit_mov_var           # struct pointer -> rax
    lea rdi, [s_mov_rax_rcx]
    call out_s
    lea rdi, [s_pop_rax]
    call out_s
    dec qword ptr [depth]
    lea rdi, [s_field_store_pre]
    call out_s
    mov rdi, [rsp+8]
    shl rdi, 3
    call out_int
    lea rdi, [s_field_store_suf]
    call out_s
.Lps_fa_done:
    pop rax
    pop rax
    pop rax
    pop rax
    pop rax
    pop rax
    pop rax
    mov edi, ';'
    call expect_kind
    call advance
    ret
.Lps_fa_shared:
    lea rdi, [msg_field_assign_shared]
    jmp fail
.Lps_unknown_field:
    lea rdi, [msg_unknown_field]
    jmp fail
.Lps_ptr_assign:                # raw-pointer binding; op on stack
    cmp qword ptr [found_mut], 0
    je .Lps_immutable
    push rax                    # offset
    push qword ptr [found_kind] # stack: [kind][off][op]
    cmp qword ptr [rsp+16], '='
    je .Lps_ptr_assign_plain
    cmp qword ptr [rsp+16], 266 # '+='
    je .Lps_ptr_assign_compound
    cmp qword ptr [rsp+16], 267 # '-='
    jne .Lps_fail
.Lps_ptr_assign_compound:
    call check_unsafe           # pointer arithmetic is unsafe
    mov rdi, [rsp+8]
    call emit_mov_var           # old pointer -> rax
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    call advance                # consume the assignment operator
    call parse_expr             # element count -> rax
    call check_i64_expr
    lea rdi, [s_shl3_rax]       # elements -> bytes
    call out_s
    lea rdi, [s_mov_pop]        # rcx = byte count, rax = pointer
    call out_s
    dec qword ptr [depth]
    cmp qword ptr [rsp+16], 266
    jne .Lps_ptr_assign_sub
    lea rdi, [s_add]
    jmp .Lps_ptr_assign_emit
.Lps_ptr_assign_sub:
    lea rdi, [s_sub]
.Lps_ptr_assign_emit:
    call out_s
    jmp .Lps_ptr_assign_store
.Lps_ptr_assign_plain:
    call advance                # consume '='
    mov rdi, [rsp]
    call parse_ptr_expr
.Lps_ptr_assign_store:
    mov rdi, [rsp+8]
    call emit_store_rax
    pop rax                     # kind
    pop rax                     # offset
    pop rax                     # operator
    mov edi, ';'
    call expect_kind
    call advance
    ret
.Lps_index_assign:              # IDENT '[' expr ']' assign_op expr ';'
    lea rdi, [assign_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lps_undefined
    cmp qword ptr [found_kind], 1
    je .Lpia_array_mut
    cmp qword ptr [found_kind], 5
    je .Lpia_mut_ok
    cmp qword ptr [found_kind], 4
    je .Lps_slice_assign_shared
    cmp qword ptr [found_kind], 7
    je .Lpia_ptr_mut
    cmp qword ptr [found_kind], 6
    je .Lps_write_const_ptr
    jmp .Lps_index_scalar
.Lpia_ptr_mut:
    call check_unsafe           # unchecked raw index write
    jmp .Lpia_mut_ok
.Lpia_array_mut:
    cmp qword ptr [found_mut], 0
    je .Lps_immutable
.Lpia_mut_ok:
    push rax                    # base / ptr-slot offset
    push qword ptr [found_len]
    push qword ptr [found_kind]
    push qword ptr [found_index] # stack: [index][kind][len][off]
    call advance                # consume '['
    call parse_expr             # index -> rax
    call check_i64_expr
    mov edi, ']'
    call expect_kind
    call advance
    mov rax, [tok_kind]
    cmp rax, '='
    je .Lpia_op_ok
    cmp rax, 266
    jb .Lps_fail
    cmp rax, 270
    ja .Lps_fail
.Lpia_op_ok:
    push qword ptr [tok_kind]   # stack: [op][index][kind][len][off]
    cmp qword ptr [rsp+16], 1
    jne .Lpia_slice_bounds
    mov rdi, [rsp+24]
    call emit_bounds_rax        # panic before the RHS runs
    jmp .Lpia_bounds_done
.Lpia_slice_bounds:
    cmp qword ptr [rsp+16], 7
    je .Lpia_bounds_done        # raw pointer: no bounds check
    mov rdi, [rsp+32]
    sub rdi, 8                  # slice length slot
    call emit_slice_bounds_rax
.Lpia_bounds_done:
    lea rdi, [s_push_rax]       # keep the checked index
    call out_s
    inc qword ptr [depth]
    cmp qword ptr [rsp], '='
    je .Lpia_plain
    cmp qword ptr [rsp+16], 1
    jne .Lpia_slice_old
    mov rdi, [rsp+8]
    call check_read_place
    mov rdi, [rsp+32]
    call emit_array_load        # old element -> rax
    jmp .Lpia_old_done
.Lpia_slice_old:
    cmp qword ptr [rsp+16], 7
    je .Lpia_ptr_old
    mov rdi, [rsp+8]
    mov esi, 5
    call check_ref_use
    jmp .Lpia_slice_old_load
.Lpia_ptr_old:
    call check_unsafe
.Lpia_slice_old_load:
    mov rdi, [rsp+32]
    call emit_slice_load        # old element -> rax
.Lpia_old_done:
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
.Lpia_plain:
    call advance                # consume the assignment operator
    call parse_expr             # right-hand side -> rax
    call check_i64_expr
    cmp qword ptr [rsp+16], 1
    jne .Lpia_slice_write_check
    mov rdi, [rsp+8]
    call check_write_place      # RHS may have borrowed the array
    jmp .Lpia_write_checked
.Lpia_slice_write_check:
    cmp qword ptr [rsp+16], 7
    je .Lpia_ptr_write_check
    mov rdi, [rsp+8]
    mov esi, 5
    call check_ref_use
    jmp .Lpia_write_checked
.Lpia_ptr_write_check:
    call check_unsafe
.Lpia_write_checked:
    cmp qword ptr [rsp], '='
    je .Lpia_store
    lea rdi, [s_mov_pop]        # rcx = rhs, rax = old element
    call out_s
    dec qword ptr [depth]
    mov rax, [rsp]
    cmp rax, 266
    je .Lpia_add
    cmp rax, 267
    je .Lpia_sub
    cmp rax, 268
    je .Lpia_mul
    cmp rax, 269
    je .Lpia_div
    lea rdi, [s_mod]
    jmp .Lpia_emit
.Lpia_add:
    lea rdi, [s_add]
    jmp .Lpia_emit
.Lpia_sub:
    lea rdi, [s_sub]
    jmp .Lpia_emit
.Lpia_mul:
    lea rdi, [s_imul]
    jmp .Lpia_emit
.Lpia_div:
    lea rdi, [s_div]
.Lpia_emit:
    call out_s
.Lpia_store:
    lea rdi, [s_pop_rcx]        # checked index -> rcx
    call out_s
    dec qword ptr [depth]
    cmp qword ptr [rsp+16], 1
    jne .Lpia_slice_store
    mov rdi, [rsp+32]
    call emit_array_store
    jmp .Lpia_stored
.Lpia_slice_store:
    mov rdi, [rsp+32]
    call emit_slice_store
.Lpia_stored:
    mov edi, ';'
    call expect_kind
    call advance
    pop rax                     # op
    pop rax                     # index
    pop rax                     # kind
    pop rax                     # len
    pop rax                     # offset
    ret
.Lps_deref_assign:              # '*' IDENT assign_op expr ';'
    call advance                # consume '*'
    cmp qword ptr [tok_kind], 257
    jne .Lps_fail
    lea rdi, [assign_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    lea rdi, [assign_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lps_undefined
    cmp qword ptr [found_kind], 2
    je .Lps_deref_assign_shared
    cmp qword ptr [found_kind], 6
    je .Lps_write_const_ptr
    cmp qword ptr [found_kind], 7
    je .Lpda_ptr_ok
    cmp qword ptr [found_kind], 3
    jne .Lps_type_mismatch
    mov rdi, [found_index]
    mov esi, 3
    call check_ref_use
    jmp .Lpda_kind_ok
.Lpda_ptr_ok:
    call check_unsafe           # raw deref write
.Lpda_kind_ok:
    mov rax, [tok_kind]
    cmp rax, '='
    je .Lpda_op_ok
    cmp rax, 266
    jb .Lps_fail
    cmp rax, 270
    ja .Lps_fail
.Lpda_op_ok:
    push qword ptr [tok_kind]   # operator
    lea rdi, [assign_name]
    call lookup_var             # reload offset/index after checks
    push rax                    # ptr-slot offset
    push qword ptr [found_index]
    push qword ptr [found_kind] # stack: [kind][index][off][op]
    mov rdi, [rsp+16]
    call emit_mov_var           # pointer -> rax
    lea rdi, [s_push_rax]       # keep it across the RHS
    call out_s
    inc qword ptr [depth]
    cmp qword ptr [rsp+24], '='
    je .Lpda_plain
    mov rdi, [rsp+16]
    call emit_mov_var
    lea rdi, [s_deref_rax]      # old value -> rax
    call out_s
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
.Lpda_plain:
    call advance                # consume the assignment operator
    call parse_expr             # right-hand side -> rax
    call check_i64_expr
    cmp qword ptr [rsp], 7
    je .Lpda_ptr_checked
    mov rdi, [rsp+8]
    mov esi, 3
    call check_ref_use          # RHS may have reborrowed it
.Lpda_ptr_checked:
    cmp qword ptr [rsp+24], '='
    je .Lpda_store
    lea rdi, [s_mov_pop]        # rcx = rhs, rax = old value
    call out_s
    dec qword ptr [depth]
    mov rax, [rsp+24]
    cmp rax, 266
    je .Lpda_add
    cmp rax, 267
    je .Lpda_sub
    cmp rax, 268
    je .Lpda_mul
    cmp rax, 269
    je .Lpda_div
    lea rdi, [s_mod]
    jmp .Lpda_emit
.Lpda_add:
    lea rdi, [s_add]
    jmp .Lpda_emit
.Lpda_sub:
    lea rdi, [s_sub]
    jmp .Lpda_emit
.Lpda_mul:
    lea rdi, [s_imul]
    jmp .Lpda_emit
.Lpda_div:
    lea rdi, [s_div]
.Lpda_emit:
    call out_s
.Lpda_store:
    lea rdi, [s_pop_rcx]        # pointer -> rcx
    call out_s
    dec qword ptr [depth]
    lea rdi, [s_store_deref_rcx]
    call out_s
    mov edi, ';'
    call expect_kind
    call advance
    pop rax                     # kind
    pop rax                     # index
    pop rax                     # offset
    pop rax                     # operator
    ret
.Lps_array_assign:
    lea rdi, [msg_array_assign]
    jmp fail
.Lps_ref_assign:
    lea rdi, [msg_ref_assign]
    jmp fail
.Lps_slice_assign_shared:
    lea rdi, [msg_slice_assign_shared]
    jmp fail
.Lps_write_const_ptr:
    lea rdi, [msg_write_const_ptr]
    jmp fail
.Lps_deref_assign_shared:
    lea rdi, [msg_deref_assign_shared]
    jmp fail
.Lps_type_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lps_index_scalar:
    lea rdi, [msg_index_scalar]
    jmp fail
.Lps_call_stmt:
    lea rdi, [save_name]
    lea rsi, [assign_name]
    call copy_name
    lea rdi, [save_name]
    call lookup_fn
    cmp rax, 0
    jge .Lps_call_stmt_go
    lea rdi, [save_name]
    lea rsi, [s_volatile_read]
    call str_eq
    test eax, eax
    jnz .Lps_intrinsic_stmt
    lea rdi, [save_name]
    lea rsi, [s_volatile_write]
    call str_eq
    test eax, eax
    jnz .Lps_intrinsic_stmt
    lea rdi, [save_name]
    lea rsi, [s_syscall_name]
    call str_eq
    test eax, eax
    jnz .Lps_intrinsic_stmt
    lea rdi, [save_name]
    lea rsi, [s_syscall6_name]
    call str_eq
    test eax, eax
    jnz .Lps_intrinsic_stmt
    lea rdi, [save_name]
    lea rsi, [s_atomic_add]
    call str_eq
    test eax, eax
    jnz .Lps_intrinsic_stmt
    lea rdi, [save_name]
    lea rsi, [s_atomic_cas]
    call str_eq
    test eax, eax
    jnz .Lps_intrinsic_stmt
    lea rdi, [save_name]
    lea rsi, [s_call_ptr]
    call str_eq
    test eax, eax
    jz .Lps_call_stmt_go        # parse_call reports undefined fn
.Lps_intrinsic_stmt:
    call .Lpat_intrinsic
    jmp .Lps_call_stmt_semi
.Lps_call_stmt_go:
    call parse_call             # current token is '('; result discarded
.Lps_call_stmt_semi:
    mov edi, ';'
    call expect_kind
    call advance
    ret
.Lps_undefined:
    lea rdi, [msg_undefined_var]
    jmp fail
.Lps_immutable:
    lea rdi, [msg_assign_immutable]
    jmp fail
.Lps_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# parse_if: 'if' expr block ('else' (block | if_stmt))?
parse_if:
    call advance                # consume 'if'
    push qword ptr [temp_depth]
    call parse_expr
    call check_bool_expr
    pop rdi
    call release_temps          # condition borrows end before body
    call new_label
    push rax                    # else label
    lea rdi, [s_je_label]
    mov rsi, [rsp]
    call emit_jump              # condition == 0 -> else / end
    call parse_block
    lea rdi, [s_kw_else]
    call tok_is_kw
    test eax, eax
    jz .Lpif_no_else
    call new_label
    push rax                    # end label; stack: [end][else]
    lea rdi, [s_jmp_label]
    mov rsi, [rsp]
    call emit_jump              # then-branch jumps over the else
    mov rdi, [rsp+8]
    call emit_label             # else:
    call advance                # consume 'else'
    lea rdi, [s_kw_if]
    call tok_is_kw
    test eax, eax
    jz .Lpif_else_block
    call parse_if               # else-if chain
    jmp .Lpif_end
.Lpif_else_block:
    call parse_block
.Lpif_end:
    mov rdi, [rsp]
    call emit_label             # end:
    pop rax
    pop rax
    ret
.Lpif_no_else:
    mov rdi, [rsp]
    call emit_label
    pop rax
    ret

# enter_loop(rdi=start label, rsi=end label): record the innermost
# loop so break/continue know where to jump.  exit_loop undoes it.
enter_loop:
    mov rax, [loop_depth]
    cmp rax, 32
    jae .Leloop_fail
    lea rcx, [loop_starts]
    mov [rcx+rax*8], rdi
    lea rcx, [loop_ends]
    mov [rcx+rax*8], rsi
    inc qword ptr [loop_depth]
    ret
.Leloop_fail:
    lea rdi, [msg_too_many_loops]
    jmp fail

exit_loop:
    dec qword ptr [loop_depth]
    ret

# parse_while: 'while' expr block.  continue re-tests the condition.
parse_while:
    call advance                # consume 'while'
    call new_label
    push rax                    # start label
    call new_label
    push rax                    # end label; stack: [end][start]
    mov rdi, [rsp+8]
    call emit_label             # start:
    push qword ptr [temp_depth]
    call parse_expr
    call check_bool_expr
    pop rdi
    call release_temps          # condition borrows end before body
    lea rdi, [s_je_label]
    mov rsi, [rsp]
    call emit_jump              # condition == 0 -> end
    mov rdi, [rsp+8]
    mov rsi, [rsp]
    call enter_loop
    call parse_block
    call exit_loop
    lea rdi, [s_jmp_label]
    mov rsi, [rsp+8]
    call emit_jump              # back to the condition
    mov rdi, [rsp]
    call emit_label             # end:
    pop rax
    pop rax
    ret

# parse_loop: 'loop' block -- runs until break/return.
parse_loop:
    call advance                # consume 'loop'
    call new_label
    push rax                    # start label
    call new_label
    push rax                    # end label; stack: [end][start]
    mov rdi, [rsp+8]
    call emit_label             # start:
    mov rdi, [rsp+8]
    mov rsi, [rsp]
    call enter_loop
    call parse_block
    call exit_loop
    lea rdi, [s_jmp_label]
    mov rsi, [rsp+8]
    call emit_jump
    mov rdi, [rsp]
    call emit_label             # end:
    pop rax
    pop rax
    ret

# parse_for: 'for' name 'in' start '..' end block.
# The loop variable is a fresh immutable i64 per the scope; the end
# value is evaluated once into a hidden slot.  continue jumps to
# the increment, break to the end.
parse_for:
    call advance                # consume 'for'
    cmp qword ptr [tok_kind], 257
    jne .Lps_fail
    lea rdi, [let_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    lea rdi, [s_kw_in]
    call expect_kw
    call advance
    push qword ptr [var_count]  # scope snapshot
    push qword ptr [frame_slots]
    call parse_expr             # start -> rax
    call check_i64_expr
    lea rdi, [let_name]
    xor esi, esi                # immutable loop variable
    xor edx, edx
    mov ecx, 1
    xor r8d, r8d
    call register_var
    push rax                    # i offset; [i][slots][vars]
    mov rdi, rax
    call emit_store_rax
    mov edi, 271                # '..'
    call expect_kind
    call advance
    call parse_expr             # end -> rax (evaluated once)
    call check_i64_expr
    lea rdi, [s_for_end_name]
    xor esi, esi
    xor edx, edx
    mov ecx, 1
    xor r8d, r8d
    call register_var
    push rax                    # end offset; [end][i][slots][vars]
    mov rdi, rax
    call emit_store_rax
    call new_label
    push rax                    # cond label
    call new_label
    push rax                    # incr label
    call new_label
    push rax                    # end label; [end][incr][cond][endoff][i][slots][vars]
    mov rdi, [rsp+16]
    call emit_label             # cond:
    mov rdi, [rsp+32]           # i -> rax
    call emit_mov_var
    lea rdi, [s_byte_load_pre]  # mov -<endoff>(%rbp), %rcx
    call out_s
    mov rdi, [rsp+24]
    call out_int
    lea rdi, [s_rbracket_rcx]
    call out_s
    lea rdi, [s_cmp_rcx_rax]    # i >= end -> done
    call out_s
    lea rdi, [s_jge_label]
    mov rsi, [rsp]
    call emit_jump
    mov rdi, [rsp+8]            # continue -> incr
    mov rsi, [rsp]
    call enter_loop
    call parse_block
    call exit_loop
    mov rdi, [rsp+8]
    call emit_label             # incr:
    mov rdi, [rsp+32]
    call emit_mov_var
    lea rdi, [s_inc_rax]
    call out_s
    mov rdi, [rsp+32]
    call emit_store_rax
    lea rdi, [s_jmp_label]
    mov rsi, [rsp+16]
    call emit_jump              # back to cond
    mov rdi, [rsp]
    call emit_label             # end:
    pop rax
    pop rax
    pop rax
    pop rax
    pop rax
    pop rax
    mov [frame_slots], rax
    call note_frame_slots
    pop rax
    mov [var_count], rax
    ret

# finish_borrow(rdi=origin, rsi=mode): acquire the borrow and
# either record it as a temporary (call arg / expression) or leave
# it for the let binding to own.  Sets expr_origin / expr_mode.
finish_borrow:
    push rdi
    push rsi                    # stack: [mode][origin]
    call acquire_borrow
    cmp qword ptr [ref_context], 0
    jne .Lfb_owned
    mov rdi, [rsp+8]
    mov rsi, [rsp]
    call temp_push
.Lfb_owned:
    pop rax
    mov [expr_mode], rax
    pop rax
    mov [expr_origin], rax
    ret

# parse_ref_expr(rdi=expected kind, rsi=context): parse a reference
# or slice value.  Pointer lands in rax; slice length in rdx.
# & copies, &mut moves; &mut coerces to & (reborrow as a call
# argument, move-and-downgrade as a let binding).
parse_ref_expr:
    mov [ref_expected], rdi
    mov [ref_context], rsi
    push rdi
    push rsi                    # stack: [context][expected]
    cmp qword ptr [tok_kind], '&'
    je .Lpre_borrow
    cmp qword ptr [tok_kind], 257
    je .Lpre_var
    cmp qword ptr [tok_kind], 275
    je .Lpre_string
    cmp qword ptr [tok_kind], '('
    je .Lpre_paren
    jmp .Lpre_mismatch
.Lpre_string:                   # "literal" as &str: ptr -> rax, len -> rdx
    cmp qword ptr [rsp+8], 15
    jne .Lpre_mismatch
    lea rdi, [s_lea_str_pre]
    call out_s
    mov rdi, [tok_val]
    call out_int
    lea rdi, [s_lea_str_suf]
    call out_s
    lea rdi, [s_mov_len_rdx]
    call out_s
    mov rax, [tok_val]
    lea rcx, [str_lens]
    mov rdi, [rcx+rax*8]
    call out_int
    lea rdi, [s_mov_len_rdx_suf]
    call out_s
    mov qword ptr [expr_kind], 15
    mov qword ptr [expr_origin], -1
    mov qword ptr [expr_mode], 0
    call advance
    jmp .Lpre_check
.Lpre_borrow:
    call parse_borrow_place
    jmp .Lpre_check
.Lpre_var:
    call parse_ref_var
    jmp .Lpre_check
.Lpre_paren:
    call advance
    mov rdi, [rsp+8]
    mov rsi, [rsp]
    call parse_ref_expr
    mov edi, ')'
    call expect_kind
    call advance
.Lpre_check:
    mov rax, [expr_kind]
    cmp rax, [rsp+8]
    je .Lpre_ok
    cmp qword ptr [rsp+8], 2
    jne .Lpre_check_slice
    cmp rax, 3                  # &mut i64 where &i64 expected
    je .Lpre_ok
    jmp .Lpre_mismatch
.Lpre_check_slice:
    cmp qword ptr [rsp+8], 4
    jne .Lpre_check_struct
    cmp rax, 5                  # &mut [i64] where &[i64] expected
    je .Lpre_ok
    jmp .Lpre_mismatch
.Lpre_check_struct:
    cmp qword ptr [rsp+8], 10
    jne .Lpre_mismatch
    cmp rax, 11                 # &mut Struct where &Struct expected
    jne .Lpre_mismatch
.Lpre_ok:
    pop rax
    pop rax
    ret
.Lpre_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail

parse_ref_var:
    lea rdi, [borrow_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    lea rdi, [borrow_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lprv_undefined
    cmp qword ptr [found_kind], 2
    jb .Lprv_mismatch
    push rax                    # offset (category check clobbers rax)
    # Category must match: &i64 vs slice vs &Struct (+ type index).
    mov rax, [ref_expected]
    and rax, -2
    mov rcx, [found_kind]
    and rcx, -2
    cmp rax, rcx
    jne .Lprv_mismatch
    cmp qword ptr [ref_expected], 10
    jb .Lprv_category_ok
    cmp qword ptr [ref_expected], 11
    ja .Lprv_category_ok
    mov rax, [found_len]
    cmp rax, [ref_expected_type]
    jne .Lprv_mismatch
.Lprv_category_ok:
    push qword ptr [found_kind]
    push qword ptr [found_index]
    mov rax, [found_index]
    lea rcx, [var_borrow_origin]
    push qword ptr [rcx+rax*8]  # stack: [origin][index][kind][off]
    mov rdi, [rsp+8]
    mov rsi, [rsp+16]
    call check_ref_use
    mov rdi, [rsp+24]
    call emit_mov_var           # pointer -> rax
    cmp qword ptr [rsp+16], 4
    je .Lprv_slice_len
    cmp qword ptr [rsp+16], 5
    je .Lprv_slice_len
    cmp qword ptr [rsp+16], 15
    jne .Lprv_loaded
.Lprv_slice_len:
    mov rdi, [rsp+24]
    sub rdi, 8
    call emit_load_rdx_var      # slice length -> rdx
.Lprv_loaded:
    cmp qword ptr [rsp+16], 3
    je .Lprv_mut_source
    cmp qword ptr [rsp+16], 5
    je .Lprv_mut_source
    cmp qword ptr [rsp+16], 11
    je .Lprv_mut_source
    # Shared source: copy.  A let copy takes its own shared borrow
    # on the origin; a call-argument copy rides the existing one.
    cmp qword ptr [ref_expected], 3
    je .Lprv_mut_through_shared
    cmp qword ptr [ref_expected], 5
    je .Lprv_mut_through_shared
    cmp qword ptr [ref_expected], 11
    je .Lprv_mut_through_shared
    mov rax, [rsp+16]
    mov [expr_kind], rax
    mov qword ptr [expr_mode], 1
    cmp qword ptr [ref_context], 0
    je .Lprv_shared_temp
    mov rdi, [rsp]
    mov esi, 1
    call acquire_borrow
    mov rax, [rsp]
    mov [expr_origin], rax
    jmp .Lprv_done
.Lprv_shared_temp:
    mov qword ptr [expr_origin], -1
    jmp .Lprv_done
.Lprv_mut_source:
    cmp qword ptr [ref_expected], 3
    je .Lprv_move
    cmp qword ptr [ref_expected], 5
    je .Lprv_move
    cmp qword ptr [ref_expected], 11
    je .Lprv_move
    # &mut where & is expected.
    mov rax, [rsp+16]
    dec rax
    mov [expr_kind], rax
    cmp qword ptr [ref_context], 0
    jne .Lprv_downgrade_move
    # Call argument: shared reborrow, source stays usable after.
    mov rdi, [rsp+8]
    mov esi, 1
    call acquire_borrow
    mov rdi, [rsp+8]
    mov esi, 1
    call temp_push
    mov rax, [rsp+8]
    mov [expr_origin], rax
    mov qword ptr [expr_mode], 1
    jmp .Lprv_done
.Lprv_downgrade_move:
    mov rax, [rsp+8]
    lea rcx, [var_moved]
    mov qword ptr [rcx+rax*8], 1
    mov rax, [rsp]
    mov [expr_origin], rax
    mov qword ptr [expr_mode], 2
    jmp .Lprv_done
.Lprv_move:
    mov rax, [rsp+8]
    lea rcx, [var_moved]
    mov qword ptr [rcx+rax*8], 1
    mov rax, [rsp+16]
    mov [expr_kind], rax
    mov rax, [rsp]
    mov [expr_origin], rax
    mov qword ptr [expr_mode], 2
    cmp qword ptr [ref_context], 0
    jne .Lprv_done
    mov rdi, [rsp]              # borrow ends when the call returns
    mov esi, 2
    call temp_push
.Lprv_done:
    pop rax
    pop rax
    pop rax
    pop rax
    ret
.Lprv_undefined:
    lea rdi, [msg_undefined_var]
    jmp fail
.Lprv_mut_through_shared:
    lea rdi, [msg_mut_through_shared]
    jmp fail
.Lprv_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail

# parse_borrow_place: current token is '&'.  Borrows a scalar, a
# whole array (as a slice), an element, a subslice range, or
# reborrows through an existing reference with &*name / &mut *name.
parse_borrow_place:
    call advance                # consume '&'
    push 0                      # mutable flag
    lea rdi, [s_kw_mut]
    call tok_is_kw
    test eax, eax
    jz .Lpbp_place
    mov qword ptr [rsp], 1
    call advance
.Lpbp_place:
    cmp qword ptr [tok_kind], '*'
    je .Lpbp_reborrow
    cmp qword ptr [tok_kind], 257
    jne .Lpbp_fail
    lea rdi, [borrow_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    cmp qword ptr [tok_kind], '['
    je .Lpbp_indexed
    # Whole-place borrow: &x, &mut x, &array, &mut array.
    lea rdi, [borrow_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lpbp_undefined
    cmp qword ptr [found_kind], 8
    je .Lpbp_whole_kind_ok
    cmp qword ptr [found_kind], 2
    jae .Lpbp_ref_to_ref
.Lpbp_whole_kind_ok:
    cmp qword ptr [rsp], 0
    je .Lpbp_whole_mut_ok
    cmp qword ptr [found_mut], 0
    je .Lpbp_borrow_immutable
.Lpbp_whole_mut_ok:
    push rax                    # offset
    push qword ptr [found_kind]
    push qword ptr [found_len]
    push qword ptr [found_index] # [index][len][kind][off][mut]
    mov rdi, [rsp]
    mov rsi, [rsp+32]
    inc rsi                     # mode: 1 shared, 2 mutable
    call finish_borrow
    cmp qword ptr [rsp+16], 1
    je .Lpbp_whole_array
    cmp qword ptr [rsp+16], 8
    je .Lpbp_whole_struct
    mov rax, [rsp+32]
    add rax, 2
    mov [expr_kind], rax
    mov rdi, [rsp+24]
    call emit_lea_var
    jmp .Lpbp_whole_done
.Lpbp_whole_struct:
    mov rax, [rsp+8]
    cmp rax, [ref_expected_type]
    jne .Lpbp_mismatch
    mov rax, [rsp+32]
    add rax, 10
    mov [expr_kind], rax
    mov rdi, [rsp+24]
    call emit_lea_var           # struct base address -> rax
    jmp .Lpbp_whole_done
.Lpbp_whole_array:
    mov rax, [rsp+32]
    add rax, 4
    mov [expr_kind], rax
    mov rdi, [rsp+24]
    call emit_lea_var           # element 0 address -> rax
    mov rdi, [rsp+8]
    call emit_mov_rdx_imm       # length -> rdx
.Lpbp_whole_done:
    pop rax
    pop rax
    pop rax
    pop rax
    pop rax                     # mutable flag
    ret
.Lpbp_reborrow:
    call advance                # consume '*'
    cmp qword ptr [tok_kind], 257
    jne .Lpbp_fail
    lea rdi, [borrow_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    lea rdi, [borrow_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lpbp_undefined
    cmp qword ptr [found_kind], 2
    jb .Lpbp_mismatch
    push rax                    # offset (check_ref_use clobbers rax)
    push qword ptr [found_kind]
    push qword ptr [found_index] # stack: [index][kind][off][mut]
    mov rdi, [rsp]
    mov rsi, [rsp+8]
    call check_ref_use
    cmp qword ptr [rsp+24], 0
    je .Lpbp_reborrow_mut_ok
    cmp qword ptr [rsp+8], 2
    je .Lpbp_mut_through_shared
    cmp qword ptr [rsp+8], 4
    je .Lpbp_mut_through_shared
    cmp qword ptr [rsp+8], 10
    je .Lpbp_mut_through_shared
.Lpbp_reborrow_mut_ok:
    mov rax, [rsp+8]
    and rax, -2                 # category base: 2 or 4
    add rax, [rsp+24]
    mov [expr_kind], rax
    mov rdi, [rsp]
    mov rsi, [rsp+24]
    inc rsi
    call finish_borrow          # borrow of the source reference
    mov rdi, [rsp+16]
    call emit_mov_var           # pointer -> rax
    cmp qword ptr [rsp+8], 4
    je .Lpbp_reborrow_slice
    cmp qword ptr [rsp+8], 5
    jne .Lpbp_reborrow_done
.Lpbp_reborrow_slice:
    mov rdi, [rsp+16]
    sub rdi, 8
    call emit_load_rdx_var      # slice length -> rdx
.Lpbp_reborrow_done:
    pop rax
    pop rax
    pop rax
    pop rax                     # mutable flag
    ret
.Lpbp_indexed:
    lea rdi, [borrow_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lpbp_undefined
    cmp qword ptr [found_kind], 1
    je .Lpbp_indexed_array
    cmp qword ptr [found_kind], 4
    je .Lpbp_indexed_slice
    cmp qword ptr [found_kind], 5
    je .Lpbp_indexed_slice
    jmp .Lpbp_index_scalar
.Lpbp_indexed_array:
    cmp qword ptr [rsp], 0
    je .Lpbp_indexed_ok
    cmp qword ptr [found_mut], 0
    je .Lpbp_borrow_immutable
    jmp .Lpbp_indexed_ok
.Lpbp_indexed_slice:
    cmp qword ptr [rsp], 0
    je .Lpbp_indexed_ok
    cmp qword ptr [found_kind], 5
    jne .Lpbp_mut_through_shared
.Lpbp_indexed_ok:
    push rax                    # offset
    push qword ptr [found_len]
    push qword ptr [found_kind]
    push qword ptr [found_index] # [index][kind][len][off][mut]
    call advance                # consume '['
    cmp qword ptr [tok_kind], 271
    je .Lpbp_range_no_start
    call parse_expr             # element index or range start
    call check_i64_expr
    cmp qword ptr [tok_kind], 271
    je .Lpbp_range
    # Element borrow: &a[i] / &mut s[i], bounds-checked.
    mov edi, ']'
    call expect_kind
    call advance
    cmp qword ptr [rsp+8], 1
    jne .Lpbp_elem_slice_bounds
    mov rdi, [rsp+16]
    call emit_bounds_rax
    jmp .Lpbp_elem_bounds_done
.Lpbp_elem_slice_bounds:
    mov rdi, [rsp+24]
    sub rdi, 8
    call emit_slice_bounds_rax
.Lpbp_elem_bounds_done:
    mov rax, [rsp+32]
    add rax, 2
    mov [expr_kind], rax
    mov rdi, [rsp]
    mov rsi, [rsp+32]
    inc rsi
    call finish_borrow
    cmp qword ptr [rsp+8], 1
    jne .Lpbp_elem_slice_ptr
    mov rdi, [rsp+24]
    call emit_lea_elem
    jmp .Lpbp_indexed_done
.Lpbp_elem_slice_ptr:
    mov rdi, [rsp+24]
    call emit_lea_slice_elem
    jmp .Lpbp_indexed_done
.Lpbp_range_no_start:
    xor edi, edi
    call emit_mov_imm           # start = 0
.Lpbp_range:
    lea rdi, [s_push_rax]       # keep the range start
    call out_s
    inc qword ptr [depth]
    call advance                # consume '..'
    cmp qword ptr [tok_kind], ']'
    je .Lpbp_range_no_end
    call parse_expr             # range end -> rax
    call check_i64_expr
    jmp .Lpbp_range_end_done
.Lpbp_range_no_end:
    cmp qword ptr [rsp+8], 1
    jne .Lpbp_range_slice_len
    mov rdi, [rsp+16]
    call emit_mov_imm           # end = array length
    jmp .Lpbp_range_end_done
.Lpbp_range_slice_len:
    mov rdi, [rsp+24]
    sub rdi, 8
    call emit_mov_var           # end = slice length
.Lpbp_range_end_done:
    mov edi, ']'
    call expect_kind
    call advance
    cmp qword ptr [rsp+8], 1
    jne .Lpbp_range_slice_bounds
    mov rdi, [rsp+16]
    call emit_range_bounds_rax  # end <= length, unsigned
    jmp .Lpbp_range_bounds_done
.Lpbp_range_slice_bounds:
    mov rdi, [rsp+24]
    sub rdi, 8
    call emit_range_slice_bounds_rax
.Lpbp_range_bounds_done:
    lea rdi, [s_pop_rcx]        # start -> rcx
    call out_s
    dec qword ptr [depth]
    lea rdi, [s_range_end_check] # start <= end, len = end-start -> rdx
    call out_s
    mov rax, [rsp+32]
    add rax, 4
    mov [expr_kind], rax
    mov rdi, [rsp]
    mov rsi, [rsp+32]
    inc rsi
    call finish_borrow
    cmp qword ptr [rsp+8], 1
    jne .Lpbp_range_slice_ptr
    lea rdi, [s_lea_var]
    call out_s
    mov rdi, [rsp+24]
    call out_int
    lea rdi, [s_range_ptr_suf]
    call out_s
    jmp .Lpbp_indexed_done
.Lpbp_range_slice_ptr:
    lea rdi, [s_mov_var]
    call out_s
    mov rdi, [rsp+24]
    call out_int
    lea rdi, [s_range_ptr_suf]
    call out_s
.Lpbp_indexed_done:
    pop rax
    pop rax
    pop rax
    pop rax
    pop rax                     # mutable flag
    ret
.Lpbp_undefined:
    lea rdi, [msg_undefined_var]
    jmp fail
.Lpbp_ref_to_ref:
    lea rdi, [msg_ref_to_ref]
    jmp fail
.Lpbp_borrow_immutable:
    lea rdi, [msg_borrow_immutable]
    jmp fail
.Lpbp_mut_through_shared:
    lea rdi, [msg_mut_through_shared]
    jmp fail
.Lpbp_index_scalar:
    lea rdi, [msg_index_scalar]
    jmp fail
.Lpbp_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lpbp_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# parse_ptr_expr(rdi=expected kind 6/7): raw-pointer value -> rax.
# Sources: &raw place, a raw-pointer variable (Copy), a call
# returning a raw pointer, p.add(n)/p.sub(n) (unsafe), an integer
# cast `addr as *mut i64` (unsafe -- this is how MMIO addresses
# enter), or an unsafe block.  Creating a raw pointer is safe;
# dereferencing it is not.
parse_ptr_expr:
    push rdi                    # expected kind
    mov qword ptr [expr_origin], -1
    mov qword ptr [expr_mode], 0
    lea rdi, [s_kw_unsafe]
    call tok_is_kw
    test eax, eax
    jnz .Lpptr_unsafe
    cmp qword ptr [tok_kind], '&'
    je .Lpptr_raw
    cmp qword ptr [tok_kind], 257
    je .Lpptr_ident
    # Integer cast: expr as *i64 / *mut i64, unsafe only.
    mov qword ptr [cast_suppressed], 1
    call parse_expr
    mov qword ptr [cast_suppressed], 0
    call check_i64_expr
    lea rdi, [s_kw_as]
    call expect_kw
    call advance
    call parse_type
    cmp qword ptr [type_kind], 6
    je .Lpptr_cast_ok
    cmp qword ptr [type_kind], 7
    jne .Lpptr_mismatch
.Lpptr_cast_ok:
    call check_unsafe
    mov rax, [type_kind]
    mov [expr_kind], rax
    jmp .Lpptr_check
.Lpptr_unsafe:
    call advance                # consume 'unsafe'
    mov edi, '{'
    call expect_kind
    call advance
    inc qword ptr [unsafe_depth]
    mov rdi, [rsp]
    call parse_ptr_expr
    dec qword ptr [unsafe_depth]
    mov edi, '}'
    call expect_kind
    call advance
    pop rax                     # inner call already checked the kind
    ret
.Lpptr_raw:
    call parse_raw_place
    jmp .Lpptr_check
.Lpptr_ident:
    call parse_ptr_ident
.Lpptr_check:
    mov rax, [expr_kind]
    cmp rax, [rsp]
    je .Lpptr_ok
    cmp qword ptr [rsp], 6
    jne .Lpptr_mismatch
    cmp rax, 7                  # *mut i64 where *i64 expected
    jne .Lpptr_mismatch
.Lpptr_ok:
    pop rax
    ret
.Lpptr_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail

parse_ptr_ident:
    lea rdi, [borrow_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    cmp qword ptr [tok_kind], '('
    je .Lppi_call
    cmp qword ptr [tok_kind], '.'
    je .Lppi_method
    lea rdi, [s_kw_as]
    call tok_is_kw
    test eax, eax
    jnz .Lppi_cast
    lea rdi, [borrow_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lppi_undefined
    cmp qword ptr [found_kind], 6
    je .Lppi_copy
    cmp qword ptr [found_kind], 7
    jne .Lppi_mismatch
.Lppi_copy:
    push rax
    push qword ptr [found_kind]
    mov rdi, [rsp+8]
    call emit_mov_var
    pop rax
    mov [expr_kind], rax
    pop rax
    ret
.Lppi_call:
    lea rdi, [borrow_name]
    call lookup_fn
    cmp rax, 0
    jl .Lppi_undefined_fn
    cmp qword ptr [sig_return_kind], 6
    je .Lppi_call_ok
    cmp qword ptr [sig_return_kind], 7
    jne .Lppi_mismatch
.Lppi_call_ok:
    push qword ptr [sig_return_kind]
    lea rdi, [save_name]
    lea rsi, [borrow_name]
    call copy_name
    call parse_call
    pop rax
    mov [expr_kind], rax
    ret
.Lppi_method:                   # p.add(n) / p.sub(n), unsafe only
    lea rdi, [borrow_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lppi_undefined
    cmp qword ptr [found_kind], 6
    je .Lppi_method_ok
    cmp qword ptr [found_kind], 7
    jne .Lppi_mismatch
.Lppi_method_ok:
    push rax                    # ptr-slot offset
    push qword ptr [found_kind] # stack: [kind][off]
    call advance                # consume '.'
    cmp qword ptr [tok_kind], 257
    jne .Lppi_fail
    lea rdi, [tok_name]
    lea rsi, [s_add_name]
    call str_eq
    test eax, eax
    jnz .Lppi_add
    lea rdi, [tok_name]
    lea rsi, [s_sub_name]
    call str_eq
    test eax, eax
    jz .Lppi_fail
    push 1                      # subtract flag; stack [sub][kind][off]
    jmp .Lppi_method_args
.Lppi_add:
    push 0
.Lppi_method_args:
    call advance                # consume method name
    mov edi, '('
    call expect_kind
    call advance
    call parse_expr             # element count -> rax
    call check_i64_expr
    mov edi, ')'
    call expect_kind
    call advance
    call check_unsafe
    lea rdi, [s_mov_rax_rcx]    # count -> rcx
    call out_s
    mov rdi, [rsp+16]
    call emit_mov_var           # pointer -> rax
    cmp qword ptr [rsp], 0
    jne .Lppi_sub_emit
    lea rdi, [s_ptr_add]
    jmp .Lppi_emit_done
.Lppi_sub_emit:
    lea rdi, [s_ptr_sub]
.Lppi_emit_done:
    call out_s
    pop rax                     # subtract flag
    pop rax
    mov [expr_kind], rax
    pop rax                     # offset
    ret
.Lppi_cast:                     # scalar_var as *i64 / *mut i64
    lea rdi, [borrow_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lppi_undefined
    cmp qword ptr [found_kind], 0
    je .Lppi_cast_load
    cmp qword ptr [found_kind], 15
    jne .Lppi_mismatch
.Lppi_cast_load:
    push rax
    mov rdi, [found_index]
    call check_read_place
    pop rdi
    call emit_mov_var
    call advance                # consume 'as'
    call parse_type
    cmp qword ptr [type_kind], 6
    je .Lppi_cast_ok
    cmp qword ptr [type_kind], 7
    jne .Lppi_mismatch
.Lppi_cast_ok:
    call check_unsafe
    mov rax, [type_kind]
    mov [expr_kind], rax
    ret
.Lppi_undefined:
    lea rdi, [msg_undefined_var]
    jmp fail
.Lppi_undefined_fn:
    lea rdi, [msg_undefined_fn]
    jmp fail
.Lppi_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lppi_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# parse_raw_place: '&raw' / '&raw mut' place -> raw pointer in rax.
# No borrow is taken: the pointer may alias anything, which is why
# dereferencing it requires unsafe.  Element indexes are still
# bounds-checked at creation.
parse_raw_place:
    call advance                # consume '&'
    lea rdi, [s_kw_raw]
    call expect_kw
    call advance
    push 0                      # mutable flag
    lea rdi, [s_kw_mut]
    call tok_is_kw
    test eax, eax
    jz .Lprp_place
    mov qword ptr [rsp], 1
    call advance
.Lprp_place:
    cmp qword ptr [tok_kind], 257
    jne .Lprp_fail
    lea rdi, [borrow_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    cmp qword ptr [tok_kind], '['
    je .Lprp_indexed
    lea rdi, [borrow_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lprp_undefined
    cmp qword ptr [found_kind], 6
    jae .Lprp_fail              # &raw of a raw pointer needs **T
    cmp qword ptr [rsp], 0
    je .Lprp_whole_mut_ok
    cmp qword ptr [found_kind], 0
    je .Lprp_whole_mut_binding
    cmp qword ptr [found_kind], 1
    je .Lprp_whole_mut_binding
    cmp qword ptr [found_kind], 3
    je .Lprp_whole_mut_ok
    cmp qword ptr [found_kind], 5
    je .Lprp_whole_mut_ok
    jmp .Lprp_mut_through_shared
.Lprp_whole_mut_binding:
    cmp qword ptr [found_mut], 0
    je .Lprp_borrow_immutable
.Lprp_whole_mut_ok:
    push rax                    # offset
    push qword ptr [found_kind] # stack: [kind][off][mut]
    mov rax, [rsp+16]
    add rax, 6
    mov [expr_kind], rax
    cmp qword ptr [rsp], 2
    jae .Lprp_whole_load
    mov rdi, [rsp+8]
    call emit_lea_var           # scalar / array element 0 address
    jmp .Lprp_whole_done
.Lprp_whole_load:
    mov rdi, [rsp+8]
    call emit_mov_var           # reference/slice target pointer
.Lprp_whole_done:
    pop rax
    pop rax
    pop rax                     # mutable flag
    ret
.Lprp_indexed:
    lea rdi, [borrow_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lprp_undefined
    cmp qword ptr [found_kind], 1
    je .Lprp_indexed_array
    cmp qword ptr [found_kind], 4
    je .Lprp_indexed_slice
    cmp qword ptr [found_kind], 5
    je .Lprp_indexed_slice
    jmp .Lprp_index_scalar
.Lprp_indexed_array:
    cmp qword ptr [rsp], 0
    je .Lprp_indexed_ok
    cmp qword ptr [found_mut], 0
    je .Lprp_borrow_immutable
    jmp .Lprp_indexed_ok
.Lprp_indexed_slice:
    cmp qword ptr [rsp], 0
    je .Lprp_indexed_ok
    cmp qword ptr [found_kind], 5
    jne .Lprp_mut_through_shared
.Lprp_indexed_ok:
    push rax                    # offset
    push qword ptr [found_len]
    push qword ptr [found_kind] # stack: [kind][len][off][mut]
    call advance                # consume '['
    call parse_expr             # index -> rax
    call check_i64_expr
    mov edi, ']'
    call expect_kind
    call advance
    cmp qword ptr [rsp], 1
    jne .Lprp_slice_bounds
    mov rdi, [rsp+8]
    call emit_bounds_rax
    jmp .Lprp_bounds_done
.Lprp_slice_bounds:
    mov rdi, [rsp+16]
    sub rdi, 8
    call emit_slice_bounds_rax
.Lprp_bounds_done:
    mov rax, [rsp+24]
    add rax, 6
    mov [expr_kind], rax
    cmp qword ptr [rsp], 1
    jne .Lprp_slice_ptr
    mov rdi, [rsp+16]
    call emit_lea_elem
    jmp .Lprp_indexed_done
.Lprp_slice_ptr:
    mov rdi, [rsp+16]
    call emit_lea_slice_elem
.Lprp_indexed_done:
    pop rax
    pop rax
    pop rax
    pop rax                     # mutable flag
    ret
.Lprp_undefined:
    lea rdi, [msg_undefined_var]
    jmp fail
.Lprp_borrow_immutable:
    lea rdi, [msg_borrow_immutable]
    jmp fail
.Lprp_mut_through_shared:
    lea rdi, [msg_mut_through_shared]
    jmp fail
.Lprp_index_scalar:
    lea rdi, [msg_index_scalar]
    jmp fail
.Lprp_fail:
    lea rdi, [msg_raw_place]
    jmp fail

# parse_struct_let: initializer for `let p: Point = Point { ... };`
# or a copy `let q: Point = p;`.  Slots are reserved first and the
# name registered after, like array literals.
parse_struct_let:
    lea rax, [struct_field_counts]
    mov rcx, [let_len]
    mov rax, [rax+rcx*8]        # field count
    add rax, [frame_slots]
    cmp rax, 256
    ja .Lpsl_frame_full
    mov [frame_slots], rax
    call note_frame_slots
    shl rax, 3
    push rax                    # base offset (field 0 slot)
    cmp qword ptr [tok_kind], 257
    jne .Lpsl_fail
    lea rdi, [tok_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lpsl_literal
    cmp qword ptr [found_kind], 8
    jne .Lpsl_literal
    mov rax, [found_len]
    cmp rax, [let_len]
    jne .Lpsl_mismatch
    push rax                    # src offset placeholder, fixed below
    lea rdi, [tok_name]
    call lookup_var
    mov [rsp], rax              # src base offset
    push qword ptr [found_index]
    call advance                # consume source name
    mov rdi, [rsp]
    call check_read_place
    pop rax                     # index
    push 0                      # field counter; [i][src][base]
.Lpsl_copy_loop:
    lea rax, [struct_field_counts]
    mov rcx, [let_len]
    mov rax, [rax+rcx*8]
    cmp [rsp], rax
    jae .Lpsl_copy_done
    mov rdi, [rsp+8]
    mov rax, [rsp]
    shl rax, 3
    sub rdi, rax
    call emit_mov_var
    mov rdi, [rsp+16]
    mov rax, [rsp]
    shl rax, 3
    sub rdi, rax
    call emit_store_rax
    inc qword ptr [rsp]
    jmp .Lpsl_copy_loop
.Lpsl_copy_done:
    pop rax
    pop rax
    jmp .Lpsl_register
.Lpsl_literal:
    lea rdi, [tok_name]
    call lookup_struct
    cmp rax, [let_len]
    jne .Lpsl_mismatch
    call advance                # consume type name
    mov edi, '{'
    call expect_kind
    call advance
    push 0                      # seen-field mask; [mask][base]
.Lpsl_field_loop:
    cmp qword ptr [tok_kind], '}'
    je .Lpsl_fields_done
    cmp qword ptr [tok_kind], 257
    jne .Lpsl_fail
    lea rdi, [field_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov rdi, [let_len]
    lea rsi, [field_name]
    call find_field
    cmp rax, 0
    jl .Lpsl_unknown_field
    push rax                    # field index; [field][mask][base]
    mov rcx, rax
    mov rax, 1
    shl rax, cl
    test rax, [rsp+8]
    jnz .Lpsl_duplicate_field
    or [rsp+8], rax
    mov edi, ':'
    call expect_kind
    call advance
    call parse_expr             # field value -> rax
    call check_i64_expr
    mov rdi, [rsp+16]
    mov rax, [rsp]
    shl rax, 3
    sub rdi, rax
    call emit_store_rax
    pop rax                     # field index
    cmp qword ptr [tok_kind], ','
    jne .Lpsl_field_loop
    call advance
    jmp .Lpsl_field_loop
.Lpsl_fields_done:
    call advance                # consume '}'
    lea rax, [struct_field_counts]
    mov rcx, [let_len]
    mov rcx, [rax+rcx*8]
    mov rax, 1
    shl rax, cl
    dec rax                     # all-fields mask
    cmp rax, [rsp]
    jne .Lpsl_missing_field
    pop rax                     # mask
.Lpsl_register:
    lea rdi, [let_name]
    mov rsi, [let_mut]
    mov edx, 8
    mov rcx, [let_len]
    pop r8                      # base offset
    call register_var
    ret
.Lpsl_frame_full:
    lea rdi, [msg_frame_full]
    jmp fail
.Lpsl_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lpsl_unknown_field:
    lea rdi, [msg_unknown_field]
    jmp fail
.Lpsl_duplicate_field:
    lea rdi, [msg_duplicate_field]
    jmp fail
.Lpsl_missing_field:
    lea rdi, [msg_missing_field]
    jmp fail
.Lpsl_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# parse_enum_let: `let s: Shape = Shape::Circle(42);` / `Shape::Empty`
# or a copy of another enum value.  Layout: tag slot, payload slot.
parse_enum_let:
    mov rax, [frame_slots]
    add rax, 2
    cmp rax, 256
    ja .Lpel_frame_full
    mov [frame_slots], rax
    call note_frame_slots
    shl rax, 3
    push rax                    # base offset (tag slot)
    cmp qword ptr [tok_kind], 257
    jne .Lpel_fail
    lea rdi, [tok_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lpel_literal
    cmp qword ptr [found_kind], 9
    jne .Lpel_literal
    mov rax, [found_len]
    cmp rax, [let_len]
    jne .Lpel_mismatch
    lea rdi, [tok_name]
    call lookup_var
    push rax                    # src base; [src][base]
    push qword ptr [found_index]
    call advance
    mov rdi, [rsp]
    call check_read_place
    pop rax
    mov rdi, [rsp]
    call emit_mov_var           # tag
    mov rdi, [rsp+8]
    call emit_store_rax
    mov rdi, [rsp]
    sub rdi, 8
    call emit_mov_var           # payload
    mov rdi, [rsp+8]
    sub rdi, 8
    call emit_store_rax
    pop rax                     # src
    jmp .Lpel_register
.Lpel_literal:
    lea rdi, [save_name]
    lea rsi, [tok_name]
    call copy_name
    lea rdi, [save_name]
    call lookup_fn
    cmp rax, 0
    jl .Lpel_not_call
    cmp qword ptr [sig_return_kind], 9
    jne .Lpel_not_call
    call advance
    cmp qword ptr [tok_kind], '('
    jne .Lpel_not_call
    call parse_call
    lea rdi, [s_push_rdx]
    call out_s
    inc qword ptr [depth]
    mov rdi, [rsp]
    call emit_store_rax
    lea rdi, [s_pop_rax]
    call out_s
    dec qword ptr [depth]
    mov rdi, [rsp]
    sub rdi, 8
    call emit_store_rax
    jmp .Lpel_register
.Lpel_not_call:
    lea rdi, [tok_name]
    call lookup_enum
    cmp rax, [let_len]
    jne .Lpel_mismatch
    call advance                # consume enum name
    mov edi, 272                # '::'
    call expect_kind
    call advance
    cmp qword ptr [tok_kind], 257
    jne .Lpel_fail
    lea rdi, [field_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov rdi, [let_len]
    lea rsi, [field_name]
    call find_variant
    cmp rax, 0
    jl .Lpel_unknown_variant
    push rax                    # tag; [tag][base]
    mov rcx, [let_len]
    shl rcx, 3
    add rcx, rax
    lea rdx, [enum_variant_payload]
    cmp qword ptr [rdx+rcx*8], 0
    je .Lpel_no_payload
    mov edi, '('
    call expect_kind
    call advance
    call parse_expr             # payload -> rax
    call check_i64_expr
    mov edi, ')'
    call expect_kind
    call advance
    jmp .Lpel_store
.Lpel_no_payload:
    xor edi, edi
    call emit_mov_imm           # payload = 0
.Lpel_store:
    mov rdi, [rsp+8]
    sub rdi, 8
    call emit_store_rax         # payload slot
    pop rdi                     # tag
    call emit_mov_imm
    mov rdi, [rsp]
    call emit_store_rax         # tag slot
.Lpel_register:
    lea rdi, [let_name]
    mov rsi, [let_mut]
    mov edx, 9
    mov rcx, [let_len]
    pop r8                      # base offset
    call register_var
    ret
.Lpel_frame_full:
    lea rdi, [msg_frame_full]
    jmp fail
.Lpel_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lpel_unknown_variant:
    lea rdi, [msg_unknown_variant]
    jmp fail
.Lpel_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# parse_enum_value(rdi=enum type index): an enum variable or literal
# as a call argument.  Tag -> rax, payload -> rdx.
parse_enum_value:
    push rdi                    # expected type
    cmp qword ptr [tok_kind], 257
    jne .Lpev_fail
    lea rdi, [tok_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lpev_literal
    cmp qword ptr [found_kind], 9
    jne .Lpev_literal
    mov rax, [found_len]
    cmp rax, [rsp]
    jne .Lpev_mismatch
    lea rdi, [tok_name]
    call lookup_var
    push rax                    # base offset; [base][type]
    push qword ptr [found_index]
    call advance
    mov rdi, [rsp]
    call check_read_place
    pop rax
    mov rdi, [rsp]
    sub rdi, 8
    call emit_load_rdx_var      # payload -> rdx
    mov rdi, [rsp]
    call emit_mov_var           # tag -> rax
    pop rax
    pop rax
    ret
.Lpev_literal:
    lea rdi, [tok_name]
    call lookup_enum
    cmp rax, [rsp]
    jne .Lpev_mismatch
    call advance
    mov edi, 272
    call expect_kind
    call advance
    cmp qword ptr [tok_kind], 257
    jne .Lpev_fail
    lea rdi, [field_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov rdi, [rsp]
    lea rsi, [field_name]
    call find_variant
    cmp rax, 0
    jl .Lpev_unknown_variant
    push rax                    # tag; [tag][type]
    mov rcx, [rsp+8]
    shl rcx, 3
    add rcx, rax
    lea rdx, [enum_variant_payload]
    cmp qword ptr [rdx+rcx*8], 0
    je .Lpev_no_payload
    mov edi, '('
    call expect_kind
    call advance
    call parse_expr             # payload -> rax
    call check_i64_expr
    mov edi, ')'
    call expect_kind
    call advance
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    pop rdi                     # tag
    call emit_mov_imm
    lea rdi, [s_pop_rdx]
    call out_s
    dec qword ptr [depth]
    pop rax
    ret
.Lpev_no_payload:
    xor edi, edi
    call emit_mov_rdx_imm       # payload = 0
    pop rdi                     # tag
    call emit_mov_imm
    pop rax
    ret
.Lpev_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lpev_unknown_variant:
    lea rdi, [msg_unknown_variant]
    jmp fail
.Lpev_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# parse_match: match enum_var { Enum::Variant(binding) => expr,
# Enum::Variant => expr, _ => expr } -- exhaustive, yields i64.
parse_match:
    call advance                # consume 'match'
    cmp qword ptr [tok_kind], 257
    jne .Lmatch_scrutinee
    lea rdi, [tok_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lmatch_scrutinee
    cmp qword ptr [found_kind], 9
    jne .Lmatch_scrutinee
    push rax                    # base offset
    push qword ptr [found_index]
    push qword ptr [found_len]  # enum type; [type][index][base]
    call advance                # consume scrutinee name
    mov rdi, [rsp+8]
    call check_read_place
    mov edi, '{'
    call expect_kind
    call advance
    call new_label
    push rax                    # end label
    push 0                      # covered-variant mask
    push 0                      # wildcard seen
    # stack: [wild][mask][end][type][index][base]
.Lmatch_arm_loop:
    cmp qword ptr [tok_kind], '}'
    je .Lmatch_done
    cmp qword ptr [tok_kind], 257
    jne .Lmatch_fail
    lea rdi, [tok_name]
    lea rsi, [s_underscore]
    call str_eq
    test eax, eax
    jnz .Lmatch_wildcard
    # Enum::Variant pattern
    lea rdi, [tok_name]
    call lookup_enum
    cmp rax, [rsp+24]
    jne .Lmatch_mismatch
    call advance
    mov edi, 272
    call expect_kind
    call advance
    cmp qword ptr [tok_kind], 257
    jne .Lmatch_fail
    lea rdi, [field_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov rdi, [rsp+24]
    lea rsi, [field_name]
    call find_variant
    cmp rax, 0
    jl .Lmatch_unknown_variant
    push rax                    # tag; [tag][wild][mask][end][type][idx][base]
    mov rcx, rax
    mov rax, 1
    shl rax, cl
    test rax, [rsp+16]
    jnz .Lmatch_duplicate_arm
    or [rsp+16], rax
    # optional payload binding
    push 0                      # has binding; [bind][tag]...
    cmp qword ptr [tok_kind], '('
    jne .Lmatch_no_binding
    call advance
    cmp qword ptr [tok_kind], 257
    jne .Lmatch_fail
    lea rdi, [borrow_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov edi, ')'
    call expect_kind
    call advance
    mov qword ptr [rsp], 1
    # binding only on payload variants
    mov rcx, [rsp+40]
    shl rcx, 3
    add rcx, [rsp+8]
    lea rdx, [enum_variant_payload]
    cmp qword ptr [rdx+rcx*8], 0
    je .Lmatch_fail
.Lmatch_no_binding:
    mov edi, '='
    call expect_kind
    call advance
    mov edi, '>'
    call expect_kind
    call advance
    # test the tag, jump around this arm when it differs
    call new_label
    push rax                    # arm label
    call new_label
    push rax                    # next label; [next][arm][bind][tag][wild][mask][end][type][idx][base]
    mov rdi, [rsp+72]
    call emit_mov_var           # tag -> rax
    lea rdi, [s_cmp_imm_rax]
    call out_s
    mov rdi, [rsp+24]
    call out_int
    lea rdi, [s_cmp_imm_rax_suf]
    call out_s
    lea rdi, [s_je_tag_label]
    mov rsi, [rsp+8]
    call emit_jump
    lea rdi, [s_jmp_label]
    mov rsi, [rsp]
    call emit_jump
    mov rdi, [rsp+8]
    call emit_label
    cmp qword ptr [rsp+16], 0
    je .Lmatch_arm_expr
    # bind payload into a fresh scoped slot
    push qword ptr [var_count]
    push qword ptr [frame_slots] # [slots][vars][next][arm][bind][tag][wild][mask][end][type][idx][base]
    lea rdi, [borrow_name]
    xor esi, esi
    xor edx, edx
    mov ecx, 1
    xor r8d, r8d
    call register_var           # rax = binding offset
    push rax
    mov rdi, [rsp+96]
    sub rdi, 8
    call emit_mov_var           # payload -> rax
    pop rdi
    call emit_store_rax
    call parse_expr
    call check_i64_expr
    pop rax
    mov [frame_slots], rax
    call note_frame_slots
    pop rax
    mov [var_count], rax
    jmp .Lmatch_arm_end
.Lmatch_arm_expr:
    call parse_expr
    call check_i64_expr
.Lmatch_arm_end:
    lea rdi, [s_jmp_label]
    mov rsi, [rsp+48]
    call emit_jump
    mov rdi, [rsp]
    call emit_label
    pop rax                     # next
    pop rax                     # arm
    pop rax                     # binding
    pop rax                     # tag
    jmp .Lmatch_arm_sep
.Lmatch_wildcard:
    call advance                # consume '_'
    mov qword ptr [rsp], 1
    mov edi, '='
    call expect_kind
    call advance
    mov edi, '>'
    call expect_kind
    call advance
    call parse_expr
    call check_i64_expr
    lea rdi, [s_jmp_label]
    mov rsi, [rsp+16]
    call emit_jump
.Lmatch_arm_sep:
    cmp qword ptr [tok_kind], ','
    jne .Lmatch_arm_loop
    call advance
    jmp .Lmatch_arm_loop
.Lmatch_done:
    call advance                # consume '}'
    cmp qword ptr [rsp], 0
    jne .Lmatch_exhaustive
    lea rax, [enum_variant_counts]
    mov rcx, [rsp+24]
    mov rcx, [rax+rcx*8]
    mov rax, 1
    shl rax, cl
    dec rax
    cmp rax, [rsp+8]
    jne .Lmatch_not_exhaustive
.Lmatch_exhaustive:
    mov rdi, [rsp+16]
    call emit_label
    pop rax
    pop rax
    pop rax
    pop rax
    pop rax
    pop rax
    mov qword ptr [scalar_kind], 0
    ret
.Lmatch_scrutinee:
    lea rdi, [msg_match_scrutinee]
    jmp fail
.Lmatch_not_exhaustive:
    lea rdi, [msg_match_exhaustive]
    jmp fail
.Lmatch_unknown_variant:
    lea rdi, [msg_unknown_variant]
    jmp fail
.Lmatch_duplicate_arm:
    lea rdi, [msg_duplicate_field]
    jmp fail
.Lmatch_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lmatch_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# Scalar kind checks: scalar_kind holds the kind of the scalar
# expression just parsed (0=i64, 12=bool).  bool is a distinct
# type: no implicit conversion either way, cast with `as`.
check_i64_expr:
    cmp qword ptr [scalar_kind], 0
    je .Lcie_ok
    cmp qword ptr [scalar_kind], 16
    jne .Lcie_fail
.Lcie_ok:
    ret
.Lcie_fail:
    lea rdi, [msg_expected_i64]
    jmp fail

check_bool_expr:
    cmp qword ptr [scalar_kind], 12
    jne .Lcbe_fail
    ret
.Lcbe_fail:
    lea rdi, [msg_expected_bool]
    jmp fail

# Integer kinds: 0=i64 13=u8 14=usize 16=unspecified literal.
# Literals coerce to the other operand's / the expected kind,
# with a range check for u8.
check_int_expr:
    cmp qword ptr [scalar_kind], 12
    je .Lcie_fail
    ret

binop_kind:                     # rdi=left kind, rsi=left literal value
    cmp qword ptr [scalar_kind], 12
    je .Lcie_fail
    cmp rdi, 16
    je .Lbk_left_lit
    cmp qword ptr [scalar_kind], 16
    je .Lbk_right_lit
    cmp rdi, [scalar_kind]
    jne .Lbk_mismatch
    mov rax, rdi
    ret
.Lbk_left_lit:
    mov rax, [scalar_kind]
    cmp rax, 13
    jne .Lbk_done
    cmp rsi, 255
    ja .Lbk_range
    jmp .Lbk_done
.Lbk_right_lit:
    mov rax, rdi
    cmp rax, 13
    jne .Lbk_set
    cmp qword ptr [expr_lit_val], 255
    ja .Lbk_range
.Lbk_set:
    mov [scalar_kind], rax
.Lbk_done:
    ret
.Lbk_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lbk_range:
    lea rdi, [msg_literal_range]
    jmp fail

check_scalar_coerce:            # rdi = expected scalar kind
    cmp [scalar_kind], rdi
    je .Lcsc_ok
    cmp qword ptr [scalar_kind], 16
    jne .Lbk_mismatch
    cmp rdi, 12
    je .Lbk_mismatch
    cmp rdi, 13
    jne .Lcsc_ok
    cmp qword ptr [expr_lit_val], 255
    ja .Lbk_range
.Lcsc_ok:
    ret

emit_u8_check:                  # trap if rax is outside 0..=255
    lea rdi, [s_u8_check]
    call out_s
    ret

parse_expr:
    jmp parse_or

# Short-circuit operators: the right side runs only when needed, so
# `0 && (1 / 0)` and `1 || (1 / 0)` never trap.  Results are 0/1.
parse_or:
    call parse_and
.Lpor_loop:
    cmp qword ptr [tok_kind], 265   # '||'
    jne .Lpor_done
    call check_bool_expr        # left operand must be bool
    call advance
    call new_label
    push rax                    # true label
    call new_label
    push rax                    # end label; stack: [end][true]
    lea rdi, [s_jne_label]
    mov rsi, [rsp+8]
    call emit_jump              # left != 0 -> true, skip the right side
    call parse_and
    call check_bool_expr        # right operand must be bool
    lea rdi, [s_jne_label]
    mov rsi, [rsp+8]
    call emit_jump
    lea rdi, [s_xor_rax]
    call out_s                  # both sides false -> 0
    lea rdi, [s_jmp_label]
    mov rsi, [rsp]
    call emit_jump
    mov rdi, [rsp+8]
    call emit_label             # true:
    lea rdi, [s_mov_one]
    call out_s
    mov rdi, [rsp]
    call emit_label             # end:
    pop rax
    pop rax
    mov qword ptr [scalar_kind], 12
    jmp .Lpor_loop
.Lpor_done:
    ret

parse_and:
    call parse_comparison
.Lpand_loop:
    cmp qword ptr [tok_kind], 264   # '&&'
    jne .Lpand_done
    call check_bool_expr
    call advance
    call new_label
    push rax                    # false label
    call new_label
    push rax                    # end label; stack: [end][false]
    lea rdi, [s_je_label]
    mov rsi, [rsp+8]
    call emit_jump              # left == 0 -> false, skip the right side
    call parse_comparison
    call check_bool_expr
    lea rdi, [s_je_label]
    mov rsi, [rsp+8]
    call emit_jump
    lea rdi, [s_mov_one]
    call out_s                  # both sides true -> 1
    lea rdi, [s_jmp_label]
    mov rsi, [rsp]
    call emit_jump
    mov rdi, [rsp+8]
    call emit_label             # false:
    lea rdi, [s_xor_rax]
    call out_s
    mov rdi, [rsp]
    call emit_label             # end:
    pop rax
    pop rax
    mov qword ptr [scalar_kind], 12
    jmp .Lpand_loop
.Lpand_done:
    ret

parse_comparison:
    call parse_bitor
.Lpc_loop:
    mov rax, [tok_kind]
    cmp rax, '<'
    je .Lpc_op
    cmp rax, '>'
    je .Lpc_op
    cmp rax, 260                # '=='
    jb .Lpc_done
    cmp rax, 263                # '>='
    ja .Lpc_done
.Lpc_op:
    mov rax, [tok_val]
    push rax                    # operator must survive the right operand
    push qword ptr [scalar_kind] # left kind
    push qword ptr [expr_lit_val] # stack: [lit][left][op]
    call advance
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    call parse_bitor
    # kind check: ==/!= need matching kinds (int or bool, literals
    # coerce); ordering needs matching integer kinds and uses
    # unsigned setcc for u8/usize.  Result is bool.
    cmp qword ptr [rsp+16], 260
    je .Lpc_eq_kinds
    cmp qword ptr [rsp+16], 261
    je .Lpc_eq_kinds
    pop rsi
    pop rdi
    call binop_kind             # rax = operand kind (bool fails)
    push rax
    jmp .Lpc_kinds_ok
.Lpc_eq_kinds:
    cmp qword ptr [rsp+8], 12
    je .Lpc_eq_bool
    cmp qword ptr [scalar_kind], 12
    je .Lpc_mismatch
    pop rsi
    pop rdi
    call binop_kind
    push rax
    jmp .Lpc_kinds_ok
.Lpc_eq_bool:
    cmp qword ptr [scalar_kind], 12
    jne .Lpc_mismatch
    pop rax
    pop rax
    push 12
.Lpc_kinds_ok:
    lea rdi, [s_mov_pop]
    call out_s
    dec qword ptr [depth]
    pop rcx                     # operand kind
    pop rax                     # the operator, again
    push rcx                    # stack: [kind]
    cmp rax, '<'
    je .Lpc_lt
    cmp rax, '>'
    je .Lpc_gt
    cmp rax, 260
    je .Lpc_eq
    cmp rax, 261
    je .Lpc_ne
    cmp rax, 262
    je .Lpc_le
    cmp qword ptr [rsp], 13
    je .Lpc_ge_u
    cmp qword ptr [rsp], 14
    je .Lpc_ge_u
    lea rdi, [s_setge]
    jmp .Lpc_emit
.Lpc_ge_u:
    lea rdi, [s_setae]
    jmp .Lpc_emit
.Lpc_lt:
    cmp qword ptr [rsp], 13
    je .Lpc_lt_u
    cmp qword ptr [rsp], 14
    je .Lpc_lt_u
    lea rdi, [s_setl]
    jmp .Lpc_emit
.Lpc_lt_u:
    lea rdi, [s_setb]
    jmp .Lpc_emit
.Lpc_gt:
    cmp qword ptr [rsp], 13
    je .Lpc_gt_u
    cmp qword ptr [rsp], 14
    je .Lpc_gt_u
    lea rdi, [s_setg]
    jmp .Lpc_emit
.Lpc_gt_u:
    lea rdi, [s_seta]
    jmp .Lpc_emit
.Lpc_eq:
    lea rdi, [s_sete]
    jmp .Lpc_emit
.Lpc_ne:
    lea rdi, [s_setne]
    jmp .Lpc_emit
.Lpc_le:
    cmp qword ptr [rsp], 13
    je .Lpc_le_u
    cmp qword ptr [rsp], 14
    je .Lpc_le_u
    lea rdi, [s_setle]
    jmp .Lpc_emit
.Lpc_le_u:
    lea rdi, [s_setbe]
.Lpc_emit:
    call out_s
    pop rax                     # discard operand kind
    mov qword ptr [scalar_kind], 12
    jmp .Lpc_loop
.Lpc_kind_fail:
    lea rdi, [msg_expected_i64]
    jmp fail
.Lpc_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lpc_done:
    ret

# Bitwise precedence (Rust-like): | loosest, then ^, then &, then
# << >>, then + -.  All sit above comparisons, below && / ||.
# Shift counts >= 64 (or negative) panic at runtime instead of
# silently masking like raw x86 -- no undefined behavior in safe code.
parse_bitor:
    call parse_bitxor
.Lpbo_loop:
    cmp qword ptr [tok_kind], '|'
    jne .Lpbo_done
    call check_int_expr
    push qword ptr [scalar_kind]
    push qword ptr [expr_lit_val]
    call advance
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    call parse_bitxor
    pop rsi
    pop rdi
    call binop_kind
    push rax
    lea rdi, [s_mov_pop]
    call out_s
    dec qword ptr [depth]
    lea rdi, [s_or]
    call out_s
    pop rax
    cmp rax, 13
    jne .Lbitor_no_u8
    call emit_u8_check
.Lbitor_no_u8:
    jmp .Lpbo_loop
.Lpbo_done:
    ret

parse_bitxor:
    call parse_bitand
.Lpbx_loop:
    cmp qword ptr [tok_kind], '^'
    jne .Lpbx_done
    call check_int_expr
    push qword ptr [scalar_kind]
    push qword ptr [expr_lit_val]
    call advance
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    call parse_bitand
    pop rsi
    pop rdi
    call binop_kind
    push rax
    lea rdi, [s_mov_pop]
    call out_s
    dec qword ptr [depth]
    lea rdi, [s_xor]
    call out_s
    pop rax
    cmp rax, 13
    jne .Lbitxor_no_u8
    call emit_u8_check
.Lbitxor_no_u8:
    jmp .Lpbx_loop
.Lpbx_done:
    ret

parse_bitand:
    call parse_shift
.Lpba_loop:
    cmp qword ptr [tok_kind], '&'
    jne .Lpba_done
    call check_int_expr
    push qword ptr [scalar_kind]
    push qword ptr [expr_lit_val]
    call advance
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    call parse_shift
    pop rsi
    pop rdi
    call binop_kind
    push rax
    lea rdi, [s_mov_pop]
    call out_s
    dec qword ptr [depth]
    lea rdi, [s_and]
    call out_s
    pop rax
    cmp rax, 13
    jne .Lbitand_no_u8
    call emit_u8_check
.Lbitand_no_u8:
    jmp .Lpba_loop
.Lpba_done:
    ret

parse_shift:
    call parse_add
.Lpsh_loop:
    mov rax, [tok_kind]
    cmp rax, 273                # '<<'
    je .Lpsh_op
    cmp rax, 274                # '>>'
    jne .Lpsh_done
.Lpsh_op:
    call check_int_expr
    push qword ptr [scalar_kind]
    push qword ptr [expr_lit_val]
    push rax                    # operator survives the right operand
    call advance
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    call parse_add
    pop r8
    pop rsi
    pop rdi
    push r8
    call binop_kind
    push rax
    lea rdi, [s_mov_pop]        # rax = left, rcx = shift count
    call out_s
    dec qword ptr [depth]
    pop r9
    pop rax
    push r9
    cmp rax, 273
    je .Lpsh_left
    lea rdi, [s_shr]
    jmp .Lpsh_emit
.Lpsh_left:
    lea rdi, [s_shl]
.Lpsh_emit:
    call out_s
    pop rax
    cmp rax, 13
    jne .Lpsh_loop
    call emit_u8_check
    jmp .Lpsh_loop
.Lpsh_done:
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
    call check_int_expr
    push qword ptr [scalar_kind]
    push qword ptr [expr_lit_val]
    mov rax, [tok_val]
    push rax
    call advance
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    call parse_mul
    pop r8
    pop rsi
    pop rdi
    push r8
    call binop_kind
    push rax
    lea rdi, [s_mov_pop]
    call out_s
    dec qword ptr [depth]
    pop r9
    pop rax
    push r9
    cmp al, '+'
    je .Lpa_add
    lea rdi, [s_sub]
    jmp .Lpa_emit
.Lpa_add:
    lea rdi, [s_add]
.Lpa_emit:
    call out_s
    pop rax
    cmp rax, 13
    jne .Lpa_loop
    call emit_u8_check
    jmp .Lpa_loop
.Lpa_done:
    ret

parse_mul:
    call parse_cast
.Lpm_loop:
    mov rax, [tok_kind]
    cmp rax, '*'
    je .Lpm_op
    cmp rax, '/'
    je .Lpm_op
    cmp rax, '%'
    jne .Lpm_done
.Lpm_op:
    call check_int_expr
    push qword ptr [scalar_kind]
    push qword ptr [expr_lit_val]
    mov rax, [tok_val]
    push rax
    call advance
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    call parse_cast
    pop r8
    pop rsi
    pop rdi
    push r8
    call binop_kind
    push rax
    lea rdi, [s_mov_pop]
    call out_s
    dec qword ptr [depth]
    pop r9
    pop rax
    push r9
    cmp al, '*'
    je .Lpm_mul
    cmp al, '%'
    je .Lpm_mod
    lea rdi, [s_div]
    jmp .Lpm_emit
.Lpm_mul:
    lea rdi, [s_imul]
    jmp .Lpm_emit
.Lpm_mod:
    lea rdi, [s_mod]
.Lpm_emit:
    call out_s
    pop rax
    cmp rax, 13
    jne .Lpm_loop
    call emit_u8_check
    jmp .Lpm_loop
.Lpm_done:
    ret

# parse_cast: unary ('as' (i64|bool))* -- explicit scalar casts.
# bool as i64 is 0/1 (no code); i64 as bool normalizes to 0/1.
parse_cast:
    call parse_unary
.Lpcast_loop:
    cmp qword ptr [cast_suppressed], 0
    jne .Lpcast_done
    lea rdi, [s_kw_as]
    call tok_is_kw
    test eax, eax
    jz .Lpcast_done
    cmp qword ptr [scalar_kind], 12
    je .Lpcast_ok
    cmp qword ptr [scalar_kind], 13
    je .Lpcast_ok
    cmp qword ptr [scalar_kind], 14
    je .Lpcast_ok
    cmp qword ptr [scalar_kind], 16
    je .Lpcast_ok
    cmp qword ptr [scalar_kind], 0
    jne .Lpcast_fail
.Lpcast_ok:
    push qword ptr [scalar_kind]
    call advance                # consume 'as'
    call parse_type
    pop rax                     # source kind
    cmp qword ptr [type_kind], 12
    je .Lpcast_to_bool
    cmp qword ptr [type_kind], 13
    je .Lpcast_to_u8
    cmp qword ptr [type_kind], 0
    je .Lpcast_to_kind
    cmp qword ptr [type_kind], 14
    jne .Lpcast_fail
.Lpcast_to_kind:
    mov rax, [type_kind]
    mov [scalar_kind], rax
    jmp .Lpcast_loop
.Lpcast_to_u8:
    cmp rax, 13
    je .Lpcast_u8_done
    lea rdi, [s_to_u8]          # truncating cast, like Rust `as`
    call out_s
.Lpcast_u8_done:
    mov qword ptr [scalar_kind], 13
    jmp .Lpcast_loop
.Lpcast_to_bool:
    cmp rax, 12
    je .Lpcast_bool_done
    lea rdi, [s_to_bool]
    call out_s
.Lpcast_bool_done:
    mov qword ptr [scalar_kind], 12
    jmp .Lpcast_loop
.Lpcast_fail:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lpcast_done:
    ret

parse_unary:
    cmp qword ptr [tok_kind], '-'
    je .Lpun_neg
    cmp qword ptr [tok_kind], '!'
    je .Lpun_not
    cmp qword ptr [tok_kind], '~'
    je .Lpun_bitnot
    cmp qword ptr [tok_kind], '+'
    je .Lpun_plus
    cmp qword ptr [tok_kind], '*'
    je .Lpun_deref
    cmp qword ptr [tok_kind], '&'
    je .Lpun_borrow_as_scalar
    jmp parse_atom
.Lpun_borrow_as_scalar:
    lea rdi, [msg_ref_as_scalar]
    jmp fail
.Lpun_deref:
    call advance                # consume '*'
    cmp qword ptr [tok_kind], '&'
    je .Lpun_deref_borrow
    cmp qword ptr [tok_kind], 257
    jne .Lpun_fail
    lea rdi, [borrow_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    lea rdi, [borrow_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lpun_undefined
    cmp qword ptr [found_kind], 2
    je .Lpun_deref_ok
    cmp qword ptr [found_kind], 3
    je .Lpun_deref_ok
    cmp qword ptr [found_kind], 6
    je .Lpun_deref_ptr
    cmp qword ptr [found_kind], 7
    jne .Lpun_mismatch
.Lpun_deref_ptr:
    call check_unsafe           # raw deref read
.Lpun_deref_ok:
    push rax                    # ptr-slot offset
    push qword ptr [found_kind]
    push qword ptr [found_index]
    cmp qword ptr [rsp+8], 6
    jae .Lpun_deref_checked
    mov rdi, [rsp]
    mov rsi, [rsp+8]
    call check_ref_use
.Lpun_deref_checked:
    mov rdi, [rsp+16]
    call emit_mov_var           # pointer -> rax
    lea rdi, [s_deref_rax]      # *pointer -> rax
    call out_s
    pop rax
    pop rax
    pop rax
    mov qword ptr [scalar_kind], 0
    ret
.Lpun_deref_borrow:             # *&x / *&mut x / *&a[i]
    push qword ptr [ref_expected]
    push qword ptr [ref_context]
    mov edi, 2                  # &i64 expected (&mut coerces)
    xor esi, esi                # temporary borrow
    call parse_ref_expr
    lea rdi, [s_deref_rax]
    call out_s
    pop rax
    mov [ref_context], rax
    pop rax
    mov [ref_expected], rax
    mov qword ptr [scalar_kind], 0
    ret
.Lpun_undefined:
    lea rdi, [msg_undefined_var]
    jmp fail
.Lpun_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail
.Lpun_fail:
    lea rdi, [msg_unexpected]
    jmp fail
.Lpun_neg:
    call advance
    call parse_unary
    call check_i64_expr
    lea rdi, [s_neg]
    call out_s
    mov qword ptr [scalar_kind], 0
    ret
.Lpun_not:
    call advance
    call parse_unary
    call check_bool_expr
    mov qword ptr [scalar_kind], 12
    lea rdi, [s_not]
    call out_s
    ret
.Lpun_bitnot:
    call advance
    call parse_unary
    call check_int_expr
    lea rdi, [s_bitnot]
    call out_s
    cmp qword ptr [scalar_kind], 13
    je .Lpun_bitnot_u8
    cmp qword ptr [scalar_kind], 16
    jne .Lpun_bitnot_done
    mov qword ptr [scalar_kind], 0
    ret
.Lpun_bitnot_u8:
    lea rdi, [s_to_u8]
    call out_s
.Lpun_bitnot_done:
    ret
.Lpun_plus:
    call advance
    call parse_unary
    call check_int_expr
    ret

parse_atom:
    mov rax, [tok_kind]
    cmp rax, 256                # INT
    je .Lpat_int
    cmp rax, 257                # IDENT
    je .Lpat_ident
    cmp rax, '('
    je .Lpat_paren
    cmp rax, 258                # KEYWORD: only true/false are values
    je .Lpat_keyword
    jmp .Lpat_fail
.Lpat_keyword:
    lea rdi, [s_kw_match]
    call tok_is_kw
    test eax, eax
    jnz parse_match
    lea rdi, [s_kw_unsafe]
    call tok_is_kw
    test eax, eax
    jnz .Lpat_unsafe_expr
    lea rdi, [s_kw_true]
    call tok_is_kw
    test eax, eax
    jnz .Lpat_true
    lea rdi, [s_kw_false]
    call tok_is_kw
    test eax, eax
    jz .Lpat_fail
    xor edi, edi
    call emit_mov_imm
    call advance
    mov qword ptr [scalar_kind], 12
    ret
.Lpat_unsafe_expr:              # unsafe { expr }
    call advance                # consume 'unsafe'
    mov edi, '{'
    call expect_kind
    call advance
    inc qword ptr [unsafe_depth]
    call parse_expr
    dec qword ptr [unsafe_depth]
    mov edi, '}'
    call expect_kind
    call advance
    ret
.Lpat_true:
    mov edi, 1
    call emit_mov_imm
    call advance
    mov qword ptr [scalar_kind], 12
    ret
.Lpat_int:
    mov rax, [tok_val]
    mov [expr_lit_val], rax
    mov rdi, rax
    call emit_mov_imm
    call advance
    mov qword ptr [scalar_kind], 16
    ret
.Lpat_paren:
    call advance
    push qword ptr [cast_suppressed]
    mov qword ptr [cast_suppressed], 0
    call parse_expr
    pop rax
    mov [cast_suppressed], rax
    mov edi, ')'
    call expect_kind
    call advance
    ret
.Lpat_ident:
    lea rdi, [save_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    cmp qword ptr [tok_kind], '('
    je .Lpat_call_or_intrinsic
    cmp qword ptr [tok_kind], '['
    je .Lpat_index
    cmp qword ptr [tok_kind], '.'
    je .Lpat_len
    lea rdi, [s_kw_as]
    call tok_is_kw
    test eax, eax
    jnz .Lpat_ptr_cast
    jmp .Lpat_var
.Lpat_call_or_intrinsic:
    lea rdi, [save_name]
    call lookup_fn
    cmp rax, 0
    jl .Lpat_intrinsic
    cmp qword ptr [sig_return_kind], 0
    je .Lpat_call_scalar
    cmp qword ptr [sig_return_kind], 12
    je .Lpat_call_scalar
    cmp qword ptr [sig_return_kind], 13
    je .Lpat_call_scalar
    cmp qword ptr [sig_return_kind], 14
    jne .Lpat_ptr_as_scalar     # raw pointer used as a scalar value
.Lpat_call_scalar:
    push qword ptr [sig_return_kind]
    call parse_call
    pop rax
    mov [scalar_kind], rax
    ret
.Lpat_intrinsic:                # volatile_read(p) / volatile_write(p, v)
    lea rdi, [save_name]
    lea rsi, [s_volatile_read]
    call str_eq
    test eax, eax
    jnz .Lpat_volatile_read
    lea rdi, [save_name]
    lea rsi, [s_volatile_write]
    call str_eq
    test eax, eax
    jnz .Lpat_volatile_write
    lea rdi, [save_name]
    lea rsi, [s_syscall_name]
    call str_eq
    test eax, eax
    jnz .Lpat_syscall
    lea rdi, [save_name]
    lea rsi, [s_syscall6_name]
    call str_eq
    test eax, eax
    jnz .Lpat_syscall6
    lea rdi, [save_name]
    lea rsi, [s_atomic_add]
    call str_eq
    test eax, eax
    jnz .Lpat_atomic_add
    lea rdi, [save_name]
    lea rsi, [s_atomic_cas]
    call str_eq
    test eax, eax
    jnz .Lpat_atomic_cas
    lea rdi, [save_name]
    lea rsi, [s_call_ptr]
    call str_eq
    test eax, eax
    jnz .Lpat_call_ptr
    jmp parse_call              # reports the undefined function
.Lpat_volatile_read:
    call advance                # consume '('
    mov edi, 6                  # *i64 expected (*mut coerces)
    call parse_ptr_expr
    mov edi, ')'
    call expect_kind
    call advance
    call check_unsafe
    lea rdi, [s_deref_rax]      # volatile load: the compiler never
    call out_s                  # reorders or caches memory access
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_volatile_write:
    call advance                # consume '('
    mov edi, 7                  # *mut i64 required
    call parse_ptr_expr
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    mov edi, ','
    call expect_kind
    call advance
    call parse_expr             # value -> rax
    call check_i64_expr
    mov edi, ')'
    call expect_kind
    call advance
    call check_unsafe
    lea rdi, [s_pop_rcx]        # pointer -> rcx
    call out_s
    dec qword ptr [depth]
    lea rdi, [s_store_deref_rcx]
    call out_s
    xor edi, edi                # volatile_write returns 0
    call emit_mov_imm
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_atomic_add:
    call advance
    mov edi, 7
    call parse_ptr_expr
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    mov edi, ','
    call expect_kind
    call advance
    call parse_expr
    call check_i64_expr
    mov edi, ')'
    call expect_kind
    call advance
    call check_unsafe
    lea rdi, [s_pop_rcx]
    call out_s
    dec qword ptr [depth]
    lea rdi, [s_lock_xadd]
    call out_s
    mov qword ptr [scalar_kind], 0
    ret
 .Lpat_atomic_cas:
    call advance
    mov edi, 7
    call parse_ptr_expr
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    mov edi, ','
    call expect_kind
    call advance
    call parse_expr
    call check_i64_expr
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    mov edi, ','
    call expect_kind
    call advance
    call parse_expr
    call check_i64_expr
    mov edi, ')'
    call expect_kind
    call advance
    call check_unsafe
    lea rdi, [s_atomic_cas_emit]
    call out_s
    sub qword ptr [depth], 2
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_call_ptr:
    call advance
    call parse_expr
    call check_i64_expr
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    mov edi, ','
    call expect_kind
    call advance
    call parse_expr
    call check_i64_expr
    mov edi, ')'
    call expect_kind
    call advance
    call check_unsafe
    lea rdi, [s_call_ptr_emit]
    call out_s
    dec qword ptr [depth]
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_syscall6:                 # syscall6(num, a1..a6) -> i64, unsafe
    call check_unsafe
    call advance
    push 7                      # total; stack [total]
    push 7                      # remaining
    jmp .Lpat_syscall_arg
.Lpat_syscall:                  # syscall(num, a1, a2, a3) -> i64, unsafe
    call check_unsafe
    call advance                # consume '('
    push 4
    push 4                      # arguments left to parse
.Lpat_syscall_arg:
    call parse_expr
    call check_i64_expr
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    dec qword ptr [rsp]
    cmp qword ptr [rsp], 0
    je .Lpat_syscall_done
    mov edi, ','
    call expect_kind
    call advance
    jmp .Lpat_syscall_arg
.Lpat_syscall_done:
    pop rax                     # discard the counter
    mov edi, ')'
    call expect_kind
    call advance
    pop rax                     # total argument count
    cmp rax, 7
    je .Lpat_syscall6_emit
    lea rdi, [s_syscall]        # pop rdx/rsi/rdi/rax, then syscall
    call out_s
    sub qword ptr [depth], 4
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_syscall6_emit:
    lea rdi, [s_syscall6]
    call out_s
    sub qword ptr [depth], 7
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_ptr_cast:                 # raw_pointer as i64
    lea rdi, [save_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lpat_undefined
    cmp qword ptr [found_kind], 6
    je .Lpat_ptr_cast_ok
    cmp qword ptr [found_kind], 7
    je .Lpat_ptr_cast_ok
    cmp qword ptr [found_kind], 15
    je .Lpat_str_cast_ok
    jmp .Lpat_var               # scalar var: parse_cast handles 'as'
.Lpat_str_cast_ok:              # &str var as *i64 (unsafe: raw bytes)
    call check_unsafe
    push rax
    mov rdi, [rsp]
    call emit_mov_var           # string pointer -> rax
    pop rax
    call advance                # consume 'as'
    call parse_type
    cmp qword ptr [type_kind], 6
    je .Lpat_str_cast_done
    cmp qword ptr [type_kind], 7
    jne .Lpat_fail
.Lpat_str_cast_done:
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_ptr_cast_ok:
    push rax
    mov rdi, [rsp]
    call emit_mov_var
    pop rax
    call advance                # consume 'as'
    call parse_type
    cmp qword ptr [type_kind], 0
    jne .Lpat_fail
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_var:
    lea rdi, [save_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lpat_const_or_undefined
    cmp qword ptr [found_kind], 1
    je .Lpat_array_as_scalar
    cmp qword ptr [found_kind], 4
    je .Lpat_slice_as_scalar
    cmp qword ptr [found_kind], 5
    je .Lpat_slice_as_scalar
    cmp qword ptr [found_kind], 6
    je .Lpat_ptr_as_scalar
    cmp qword ptr [found_kind], 7
    je .Lpat_ptr_as_scalar
    cmp qword ptr [found_kind], 8
    je .Lpat_struct_as_scalar
    cmp qword ptr [found_kind], 9
    je .Lpat_enum_question
    cmp qword ptr [found_kind], 0
    je .Lpat_var_ok
    cmp qword ptr [found_kind], 12
    je .Lpat_var_ok
    cmp qword ptr [found_kind], 13
    je .Lpat_var_ok
    cmp qword ptr [found_kind], 14
    jne .Lpat_ref_as_scalar
.Lpat_var_ok:
    push rax
    push qword ptr [found_kind]
    mov rdi, [found_index]
    call check_read_place       # no direct read under &mut
    pop rax
    mov [scalar_kind], rax
    pop rdi
    call emit_mov_var
    ret
.Lpat_const_or_undefined:
    lea rdi, [save_name]
    call lookup_fn
    cmp rax, 0
    jl .Lpat_not_fn_addr
    lea rdi, [s_lea_fn_pre]
    call out_s
    lea rdi, [save_name]
    call out_s
    lea rdi, [s_lea_str_suf]
    call out_s
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_not_fn_addr:
    lea rdi, [save_name]
    call lookup_const
    cmp rax, 0
    jl .Lpat_undefined
    mov rdi, [found_const_value]
    call emit_mov_imm
    mov rax, [found_const_kind]
    mov [scalar_kind], rax
    ret
.Lpat_index:                    # IDENT '[' expr ']' -- bounds-checked
    lea rdi, [save_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lpat_undefined
    cmp qword ptr [found_kind], 1
    je .Lpat_index_ok
    cmp qword ptr [found_kind], 4
    je .Lpat_index_ok
    cmp qword ptr [found_kind], 5
    je .Lpat_index_ok
    cmp qword ptr [found_kind], 15
    je .Lpat_index_ok
    cmp qword ptr [found_kind], 6
    je .Lpat_index_ptr
    cmp qword ptr [found_kind], 7
    jne .Lpat_index_scalar
.Lpat_index_ptr:
    call check_unsafe           # unchecked raw index read
.Lpat_index_ok:
    push rax                    # base / ptr-slot offset
    push qword ptr [found_len]
    push qword ptr [found_kind]
    push qword ptr [found_index] # stack: [index][kind][len][off]
    call advance                # consume '['
    call parse_expr             # index -> rax
    call check_i64_expr
    mov edi, ']'
    call expect_kind
    call advance
    cmp qword ptr [rsp+8], 1
    jne .Lpat_index_slice
    mov rdi, [rsp]
    call check_read_place
    mov rdi, [rsp+16]
    call emit_bounds_rax
    mov rdi, [rsp+24]
    call emit_array_load
    jmp .Lpat_index_done
.Lpat_index_slice:
    cmp qword ptr [rsp+8], 15
    je .Lpat_index_str
    cmp qword ptr [rsp+8], 6
    jae .Lpat_index_ptr_load
    mov rdi, [rsp]
    mov rsi, [rsp+8]
    call check_ref_use
    mov rdi, [rsp+24]
    sub rdi, 8                  # slice length slot
    call emit_slice_bounds_rax
    jmp .Lpat_index_ptr_load
.Lpat_index_str:
    mov rdi, [rsp]
    mov rsi, [rsp+8]
    call check_ref_use
    mov rdi, [rsp+24]
    sub rdi, 8                  # string length slot
    call emit_slice_bounds_rax
    lea rdi, [s_byte_load_pre]
    call out_s
    mov rdi, [rsp+24]
    call out_int
    lea rdi, [s_byte_load_mid]
    call out_s
    jmp .Lpat_index_done
.Lpat_index_ptr_load:
    mov rdi, [rsp+24]
    call emit_slice_load
.Lpat_index_done:
    pop rax
    pop rax
    pop rax
    pop rax
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_len:                      # IDENT '.' 'len' '(' ')'
    lea rdi, [save_name]
    call lookup_var
    cmp qword ptr [found], 0
    je .Lpat_undefined
    cmp qword ptr [found_kind], 1
    je .Lpat_len_ok
    cmp qword ptr [found_kind], 4
    je .Lpat_len_ok
    cmp qword ptr [found_kind], 5
    je .Lpat_len_ok
    cmp qword ptr [found_kind], 8
    je .Lpat_len_ok
    cmp qword ptr [found_kind], 10
    je .Lpat_len_ok
    cmp qword ptr [found_kind], 11
    je .Lpat_len_ok
    cmp qword ptr [found_kind], 15
    jne .Lpat_len_scalar
.Lpat_len_ok:
    push rax                    # offset
    push qword ptr [found_len]
    push qword ptr [found_kind]
    push qword ptr [found_index] # stack: [index][kind][len][off]
    call advance                # consume '.'
    cmp qword ptr [tok_kind], 257
    jne .Lpat_fail
    cmp qword ptr [rsp+8], 8    # struct value: field access
    je .Lpat_field
    cmp qword ptr [rsp+8], 10   # &Struct: field access
    je .Lpat_field
    cmp qword ptr [rsp+8], 11   # &mut Struct: field access
    je .Lpat_field
    lea rdi, [tok_name]
    lea rsi, [s_len]
    call str_eq
    test eax, eax
    jnz .Lpat_len_method
    lea rdi, [tok_name]
    lea rsi, [s_get_unchecked]
    call str_eq
    test eax, eax
    jz .Lpat_fail
    # get_unchecked(i): no bounds check, unsafe only.
    call advance
    mov edi, '('
    call expect_kind
    call advance
    call parse_expr             # index -> rax
    call check_i64_expr
    mov edi, ')'
    call expect_kind
    call advance
    call check_unsafe
    cmp qword ptr [rsp+8], 1
    jne .Lpat_unchecked_slice
    mov rdi, [rsp]
    call check_read_place
    mov rdi, [rsp+24]
    call emit_array_load
    jmp .Lpat_len_done
.Lpat_unchecked_slice:
    mov rdi, [rsp]
    mov rsi, [rsp+8]
    call check_ref_use
    mov rdi, [rsp+24]
    call emit_slice_load
    jmp .Lpat_len_done
.Lpat_len_method:
    call advance
    mov edi, '('
    call expect_kind
    call advance
    mov edi, ')'
    call expect_kind
    call advance
    cmp qword ptr [rsp+8], 1
    jne .Lpat_len_slice
    mov rdi, [rsp]
    call check_read_place
    mov rdi, [rsp+16]
    call emit_mov_imm
    jmp .Lpat_len_done
.Lpat_len_slice:
    mov rdi, [rsp]
    mov rsi, [rsp+8]
    call check_ref_use
    mov rdi, [rsp+24]
    sub rdi, 8                  # slice length slot
    call emit_mov_var
.Lpat_len_done:
    pop rax
    pop rax
    pop rax
    pop rax
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_field:                    # p.x / r.x -- stack [index][kind][len][off]
    lea rdi, [field_name]
    lea rsi, [tok_name]
    call copy_name
    call advance
    mov rdi, [rsp+16]           # struct type index
    lea rsi, [field_name]
    call find_field
    cmp rax, 0
    jl .Lpat_method_call
    push rax                    # field index; [field][index][kind][len][off]
    cmp qword ptr [rsp+16], 8
    jne .Lpat_field_ref
    mov rdi, [rsp+8]
    call check_read_place
    mov rdi, [rsp+32]
    mov rax, [rsp]
    shl rax, 3
    sub rdi, rax
    call emit_mov_var
    jmp .Lpat_field_done
.Lpat_method_call:
    cmp qword ptr [tok_kind], '('
    jne .Lpat_unknown_field
    mov rax, [rsp+16]
    shl rax, 6
    lea rsi, [struct_names]
    add rsi, rax
    lea rdi, [save_name]
    call copy_name
    lea rcx, [save_name]
.Lmeth_len:
    cmp byte ptr [rcx], 0
    je .Lmeth_us
    inc rcx
    jmp .Lmeth_len
.Lmeth_us:
    mov byte ptr [rcx], '_'
    inc rcx
    lea rdx, [field_name]
.Lmeth_copy:
    mov al, [rdx]
    mov [rcx], al
    test al, al
    jz .Lmeth_done
    inc rcx
    inc rdx
    jmp .Lmeth_copy
.Lmeth_done:
    mov rax, [rsp+24]
    mov [method_self_off], rax
    mov rax, [rsp+8]
    mov [method_self], rax
    pop rax
    pop rax
    pop rax
    pop rax
    call parse_call
    ret
.Lpat_field_ref:
    mov rdi, [rsp+8]
    mov rsi, [rsp+16]
    call check_ref_use
    mov rdi, [rsp+32]
    call emit_mov_var           # struct pointer -> rax
    lea rdi, [s_field_load_pre]
    call out_s
    mov rdi, [rsp]
    shl rdi, 3
    call out_int
    lea rdi, [s_field_load_suf]
    call out_s
.Lpat_field_done:
    pop rax
    pop rax
    pop rax
    pop rax
    pop rax
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_unknown_field:
    lea rdi, [msg_unknown_field]
    jmp fail
.Lpat_undefined:
    lea rdi, [msg_undefined_var]
    jmp fail
.Lpat_array_as_scalar:
    lea rdi, [msg_array_as_scalar]
    jmp fail
.Lpat_ref_as_scalar:
    lea rdi, [msg_ref_as_scalar]
    jmp fail
.Lpat_slice_as_scalar:
    lea rdi, [msg_slice_as_scalar]
    jmp fail
.Lpat_ptr_as_scalar:
    lea rdi, [msg_ptr_as_scalar]
    jmp fail
.Lpat_struct_as_scalar:
    lea rdi, [msg_struct_as_scalar]
    jmp fail
.Lpat_enum_question:
    cmp qword ptr [tok_kind], '?'
    jne .Lpat_enum_as_scalar
    push rax                    # base offset
    call advance
    call new_label
    push rax                    # ok label; [label][base]
    lea rdi, [s_cmpq_imm]
    call out_s
    xor edi, edi
    call out_int
    lea rdi, [s_comma_neg]
    call out_s
    mov rdi, [rsp+8]
    call out_int
    lea rdi, [s_rbp_nl]
    call out_s
    lea rdi, [s_je_only]
    call out_s
    mov rdi, [rsp]
    call out_int
    lea rdi, [s_nl]
    call out_s
    mov rdi, [rsp+8]
    call emit_mov_var           # tag -> rax
    mov rdi, [rsp+8]
    sub rdi, 8
    call emit_load_rdx_var      # payload -> rdx
    lea rdi, [s_leave_ret]
    call out_s
    pop rdi
    call emit_label
    pop rdi
    sub rdi, 8
    call emit_mov_var           # payload -> rax
    mov qword ptr [scalar_kind], 0
    ret
.Lpat_enum_as_scalar:
    lea rdi, [msg_enum_as_scalar]
    jmp fail
.Lpat_index_scalar:
    lea rdi, [msg_index_scalar]
    jmp fail
.Lpat_len_scalar:
    lea rdi, [msg_len_scalar]
    jmp fail
.Lpat_fail:
    lea rdi, [msg_unexpected]
    jmp fail

# parse_call: save_name holds the callee, current token is '('.
# The signature pre-scan types every argument; temporary borrows
# live until the call returns.  Emits the call; result in rax.
parse_call:
    lea rdi, [save_name]
    call lookup_fn
    cmp rax, 0
    jl .Lpcall_undefined
    push rax                    # signature index
    push qword ptr [sig_param_count]
    push qword ptr [ref_expected]
    push qword ptr [ref_context]
    push qword ptr [temp_depth] # borrow checkpoint for this call
    push 0                      # argument count
    push 0                      # register slots used
    # stack: [regs][argc][temp][ctx][expected][params][sig]
    mov rax, [call_depth]       # stash the callee name in its nesting slot
    cmp rax, 64
    jae .Lpat_fail
    shl rax, 6
    lea rdi, [call_names]
    add rdi, rax
    lea rsi, [save_name]
    call copy_name
    mov rax, [call_depth]
    lea rcx, [ref_type_stack]
    mov rdx, [ref_expected_type]
    mov [rcx+rax*8], rdx
    inc qword ptr [call_depth]
    call advance                # consume '('
    cmp qword ptr [method_self], 0
    je .Lpc_no_self
    cmp qword ptr [method_self], 8
    jne .Lpc_self_ref
    mov rdi, [method_self_off]
    call emit_lea_var
    jmp .Lpc_self_push
.Lpc_self_ref:
    mov rdi, [method_self_off]
    call emit_mov_var
.Lpc_self_push:
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    mov qword ptr [rsp+8], 1    # argc
    mov qword ptr [rsp], 1      # regs
    mov qword ptr [method_self], 0
.Lpc_no_self:
    cmp qword ptr [tok_kind], ')'
    je .Lpat_args_done
.Lpat_arg_loop:
    mov rax, [rsp+8]
    cmp rax, [rsp+40]
    jae .Lpcall_arg_count       # more arguments than parameters
    mov rax, [rsp+48]
    imul rax, 16
    add rax, [rsp+8]
    lea rcx, [fn_param_types]
    mov rdx, [rcx+rax*8]
    mov [sig_param_type], rdx
    mov [ref_expected_type], rdx
    lea rcx, [fn_param_kinds]
    mov rax, [rcx+rax*8]        # expected kind for this argument
    push rax                    # stack shifts by one slot
    cmp rax, 0
    je .Lpat_scalar_arg
    cmp rax, 12
    je .Lpat_scalar_arg
    cmp rax, 13
    je .Lpat_scalar_arg
    cmp rax, 14
    jne .Lpat_ref_arg
.Lpat_scalar_arg:
    call parse_expr             # scalar argument -> rax
    mov rdi, [rsp]              # expected kind (literals coerce)
    call check_scalar_coerce
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    inc qword ptr [rsp+8]       # register slots++
    jmp .Lpat_arg_done
.Lpat_ref_arg:
    cmp qword ptr [rsp], 9
    je .Lpat_enum_arg
    cmp qword ptr [rsp], 6
    je .Lpat_ptr_arg
    cmp qword ptr [rsp], 7
    je .Lpat_ptr_arg
    mov rdi, [rsp]
    xor esi, esi                # temporary borrow context
    call parse_ref_expr         # pointer -> rax, slice len -> rdx
    jmp .Lpat_ref_arg_done
.Lpat_enum_arg:
    mov rdi, [sig_param_type]
    call parse_enum_value       # tag -> rax, payload -> rdx
    jmp .Lpat_ref_arg_done
.Lpat_ptr_arg:
    mov rdi, [rsp]
    call parse_ptr_expr         # raw pointer -> rax
.Lpat_ref_arg_done:
    lea rdi, [s_push_rax]
    call out_s
    inc qword ptr [depth]
    inc qword ptr [rsp+8]       # register slots++
    cmp qword ptr [rsp], 4
    je .Lpat_slice_arg
    cmp qword ptr [rsp], 5
    je .Lpat_slice_arg
    cmp qword ptr [rsp], 9
    je .Lpat_slice_arg
    cmp qword ptr [rsp], 15
    jne .Lpat_arg_done
.Lpat_slice_arg:
    lea rdi, [s_push_rdx]       # slice length is the next register
    call out_s
    inc qword ptr [depth]
    inc qword ptr [rsp+8]
.Lpat_arg_done:
    pop rax                     # expected kind
    inc qword ptr [rsp+8]       # arg_count++
    cmp qword ptr [tok_kind], ','
    jne .Lpat_args_done
    call advance
    jmp .Lpat_arg_loop
.Lpat_args_done:
    mov edi, ')'
    call expect_kind
    call advance
    mov rax, [rsp+8]
    cmp rax, [rsp+40]
    jne .Lpcall_arg_count       # fewer arguments than parameters
    cmp qword ptr [rsp], 6
    ja .Lpat_stack_args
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
.Lpat_stack_args:
    # Slots > 6: all args are pushed (arg N on top).  Load the six
    # register args from their stack slots, copy stack args down
    # to rsp.. in order, adjust rsp for 16-byte alignment, and
    # clean up after the call.  [rsp] = total slots N.
    mov rax, [depth]
    sub rax, [rsp]              # depth before arguments
    mov rcx, [rsp]
    sub rcx, 6                  # S = stack slots
    add rax, rcx
    and rax, 1                  # pad = (depth0 + S) odd ? 1 : 0
    push rax                    # [pad] over call stack
    lea rdi, [s_sub_rsp_pre]    # scratch area below the pushed args
    call out_s
    mov rax, [rsp+8]
    sub rax, 6
    add rax, [rsp]
    shl rax, 3
    mov rdi, rax
    call out_int
    lea rdi, [s_add_rsp_suf]
    call out_s
    mov qword ptr [tmp_i], 0
.Lpat_sa_reg_loop:
    cmp qword ptr [tmp_i], 6
    jae .Lpat_sa_copy_init
    lea rdi, [s_mov_pre]
    call out_s
    mov rax, [rsp+8]            # N
    dec rax
    sub rax, [tmp_i]
    mov rcx, [rsp+8]
    sub rcx, 6
    add rcx, [rsp]
    add rax, rcx
    shl rax, 3
    mov rdi, rax
    call out_int
    lea rdi, [s_rsp_comma]
    call out_s
    mov rax, [tmp_i]
    lea rcx, [arg_regs]
    mov rdi, [rcx+rax*8]
    call out_s
    mov edi, 10
    call out_ch
    inc qword ptr [tmp_i]
    jmp .Lpat_sa_reg_loop
.Lpat_sa_copy_init:
    mov rax, [rsp+8]
    dec rax
    mov [tmp_i], rax            # k = N-1 down to 6
.Lpat_sa_copy_loop:
    cmp qword ptr [tmp_i], 6
    jb .Lpat_sa_pad
    lea rdi, [s_mov_pre]
    call out_s
    mov rax, [rsp+8]
    dec rax
    sub rax, [tmp_i]
    mov rcx, [rsp+8]
    sub rcx, 6
    add rcx, [rsp]
    add rax, rcx
    shl rax, 3
    mov rdi, rax
    call out_int
    lea rdi, [s_rsp_r10]
    call out_s
    lea rdi, [s_mov_r10_rsp]
    call out_s
    mov rax, [tmp_i]
    sub rax, 6
    add rax, [rsp]              # + pad
    shl rax, 3
    mov rdi, rax
    call out_int
    lea rdi, [s_rsp_nl]
    call out_s
    dec qword ptr [tmp_i]
    jmp .Lpat_sa_copy_loop
.Lpat_sa_pad:
    cmp qword ptr [rsp], 0
    je .Lpat_sa_done
    lea rdi, [s_add_rsp_pre]
    call out_s
    mov edi, 8
    call out_int
    lea rdi, [s_add_rsp_suf]
    call out_s
.Lpat_sa_done:
    pop rax                     # pad
    mov rcx, [rsp]              # N
    mov rdx, rcx
    sub rcx, 6                  # S
    add rdx, rcx
    shl rdx, 3
    mov [call_cleanup_bytes], rdx
    add rcx, rax
    mov [call_cleanup_slots], rcx
    sub qword ptr [depth], 6
    add [depth], rax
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
    cmp qword ptr [call_cleanup_bytes], 0
    je .Lpat_no_cleanup
    lea rdi, [s_add_rsp_pre]
    call out_s
    mov rdi, [call_cleanup_bytes]
    call out_int
    lea rdi, [s_add_rsp_suf]
    call out_s
    mov rax, [call_cleanup_slots]
    sub [depth], rax
    mov qword ptr [call_cleanup_bytes], 0
    mov qword ptr [call_cleanup_slots], 0
.Lpat_no_cleanup:
    dec qword ptr [call_depth]
    mov rax, [call_depth]
    lea rcx, [ref_type_stack]
    mov rax, [rcx+rax*8]
    mov [ref_expected_type], rax
    pop rax                     # register slots
    pop rax                     # argument count
    pop rdi                     # temporary-borrow checkpoint
    call release_temps          # argument borrows end at return
    pop rax
    mov [ref_context], rax
    pop rax
    mov [ref_expected], rax
    pop rax                     # parameter count
    pop rax                     # signature index
    ret
.Lpcall_undefined:
    lea rdi, [msg_undefined_fn]
    jmp fail
.Lpcall_arg_count:
    lea rdi, [msg_arg_count]
    jmp fail
.Lpat_arg_mismatch:
    lea rdi, [msg_type_mismatch]
    jmp fail

# =====================================================================
# DATA
# =====================================================================
    .section .rodata
msg_usage:      .asciz "usage: pirbac <input.prr> <output.s>\n"
msg_loc_line:   .asciz " (line "
msg_loc_col:    .asciz ", column "
msg_open_in:    .asciz "error: cannot open input file\n"
msg_read:       .asciz "error: cannot read input file\n"
msg_src_big:    .asciz "error: source file too large (max 262144 bytes)\n"
msg_mod_open: .asciz "error: cannot open module file (mod name; needs name.prr beside the input)\n"
msg_mod_syntax: .asciz "error: malformed mod declaration (want: mod name;)\n"
msg_dup_const: .asciz "error: duplicate constant name\n"
msg_out_big:    .asciz "error: generated assembly too large\n"
msg_open_out:   .asciz "error: cannot create output file\n"
msg_write:      .asciz "error: cannot write output file\n"
msg_bad_char:   .asciz "error: unexpected character\n"
msg_unexpected: .asciz "error: unexpected token\n"
msg_too_many_args: .asciz "error: too many arguments (max 16 slots)\n"
msg_too_many_vars: .asciz "error: too many live variables in one function (max 32)\n"
msg_undefined_var: .asciz "error: undefined variable\n"
msg_assign_immutable: .asciz "error: cannot assign to immutable variable (declare it with let mut)\n"
msg_break_outside: .asciz "error: break outside of a loop\n"
msg_continue_outside: .asciz "error: continue outside of a loop\n"
msg_duplicate_param: .asciz "error: duplicate parameter name\n"
msg_ident_too_long: .asciz "error: identifier too long (max 63 characters)\n"
msg_int_too_large: .asciz "error: integer literal too large for i64\n"
msg_unterminated_comment: .asciz "error: unterminated block comment\n"
msg_unterminated_string: .asciz "error: unterminated string literal\n"
msg_bad_escape: .asciz "error: unknown escape in string literal\n"
msg_string_too_large: .asciz "error: too many/too large string literals\n"
msg_too_many_loops: .asciz "error: loops nested too deeply (max 32)\n"
msg_frame_full: .asciz "error: function frame full (max 32 i64 slots of locals)\n"
msg_array_too_large: .asciz "error: array too large (max 32 elements)\n"
msg_array_literal: .asciz "error: array initializer must be an array literal\n"
msg_array_len: .asciz "error: array literal length does not match the declared type\n"
msg_array_assign: .asciz "error: cannot assign to a whole array (assign an element instead)\n"
msg_array_as_scalar: .asciz "error: array used as an i64 value (index it or use .len())\n"
msg_index_scalar: .asciz "error: cannot index a non-array value\n"
msg_len_scalar: .asciz "error: .len() is only available on arrays and slices\n"
msg_duplicate_fn: .asciz "error: duplicate function definition\n"
msg_undefined_fn: .asciz "error: undefined function\n"
msg_arg_count: .asciz "error: wrong number of arguments\n"
msg_type_mismatch: .asciz "error: type mismatch\n"
msg_expected_bool: .asciz "error: expected bool (conditions and &&/||/! need bool, not i64)\n"
msg_expected_i64: .asciz "error: expected i64 (bool is its own type; cast with 'as i64')\n"
msg_literal_range: .asciz "error: integer literal out of range for u8\n"
msg_borrow_conflict: .asciz "error: borrow conflict (value is already borrowed)\n"
msg_borrow_immutable: .asciz "error: cannot borrow an immutable value as mutable (declare it with let mut)\n"
msg_use_moved: .asciz "error: use of moved mutable reference\n"
msg_mut_through_shared: .asciz "error: cannot borrow as mutable through a shared reference\n"
msg_ref_as_scalar: .asciz "error: reference used as an i64 value (dereference it with *)\n"
msg_slice_as_scalar: .asciz "error: slice used as an i64 value (index it or use .len())\n"
msg_ref_assign: .asciz "error: cannot assign to a whole reference or slice yet (declare a new binding)\n"
msg_array_param: .asciz "error: arrays cannot be parameters yet (pass a slice: &[i64] or &mut [i64])\n"
msg_return_type: .asciz "error: functions return i64, bool or a raw pointer for now (references cannot escape yet)\n"
msg_main_missing: .asciz "error: program must define fn main() -> i64\n"
msg_too_many_fns: .asciz "error: too many functions (max 256)\n"
msg_ref_to_ref: .asciz "error: reference to a reference is not supported yet (use &*name to reborrow)\n"
msg_deref_assign_shared: .asciz "error: cannot assign through a shared reference\n"
msg_slice_assign_shared: .asciz "error: cannot assign through a shared slice\n"
msg_unsafe_required: .asciz "error: this operation requires an unsafe block\n"
msg_ptr_as_scalar: .asciz "error: raw pointer used as an i64 value (dereference it in unsafe, or cast with as i64)\n"
msg_write_const_ptr: .asciz "error: cannot assign through a *i64 raw pointer (use *mut i64)\n"
msg_raw_place: .asciz "error: &raw needs a place (variable, array, or element)\n"
s_kw_unsafe: .asciz "unsafe"
s_kw_raw:    .asciz "raw"
s_kw_as:     .asciz "as"
s_kw_struct: .asciz "struct"
s_kw_const:  .asciz "const"
s_kw_defer:  .asciz "defer"
s_kw_impl:   .asciz "impl"
s_kw_trait:  .asciz "trait"
s_kw_enum:   .asciz "enum"
s_kw_match:  .asciz "match"
s_kw_str:    .asciz "str"
msg_duplicate_type: .asciz "error: duplicate type definition\n"
msg_unknown_type: .asciz "error: unknown type\n"
msg_unknown_field: .asciz "error: unknown struct field\n"
msg_unknown_variant: .asciz "error: unknown enum variant\n"
msg_missing_field: .asciz "error: struct literal is missing a field\n"
msg_duplicate_field: .asciz "error: duplicate field in struct literal\n"
msg_match_exhaustive: .asciz "error: match is not exhaustive (add the missing variants or _)\n"
msg_match_scrutinee: .asciz "error: match needs an enum value\n"
msg_struct_as_scalar: .asciz "error: struct used as an i64 value (read a field instead)\n"
msg_enum_as_scalar: .asciz "error: enum used as an i64 value (match on it instead)\n"
msg_field_assign_shared: .asciz "error: cannot assign a field through a shared reference\n"
msg_too_many_types: .asciz "error: too many struct/enum types or fields/variants\n"
msg_struct_param: .asciz "error: structs are passed by reference (use &Struct or &mut Struct)\n"
s_volatile_read: .asciz "volatile_read"
s_volatile_write: .asciz "volatile_write"
s_syscall_name: .asciz "syscall"
s_syscall6_name: .asciz "syscall6"
s_atomic_add: .asciz "atomic_add"
s_atomic_cas: .asciz "atomic_cas"
s_call_ptr:   .asciz "call_ptr"
s_lock_xadd:  .asciz "    lock xadd %rax, (%rcx)\n"
s_atomic_cas_emit: .asciz "    mov %rax, %rdx\n    pop %rax\n    pop %rcx\n    lock cmpxchg %rdx, (%rcx)\n    sete %al\n    movzbq %al, %rax\n"
s_call_ptr_emit: .asciz "    mov %rax, %rdi\n    pop %rcx\n    call *%rcx\n"
s_get_unchecked: .asciz "get_unchecked"
s_add_name:  .asciz "add"
s_sub_name:  .asciz "sub"

s_kw_fn:     .asciz "fn"
s_kw_let:    .asciz "let"
s_kw_return: .asciz "return"
s_kw_if:     .asciz "if"
s_kw_else:   .asciz "else"
s_i64:       .asciz "i64"
s_kw_i32:    .asciz "i32"
s_kw_u8:     .asciz "u8"
s_kw_bool:   .asciz "bool"
s_kw_usize:  .asciz "usize"
s_kw_while:  .asciz "while"
s_kw_mut:    .asciz "mut"
s_kw_break:  .asciz "break"
s_kw_continue: .asciz "continue"
s_kw_loop:   .asciz "loop"
s_kw_for:    .asciz "for"
s_kw_in:     .asciz "in"
s_for_end_name: .asciz ".for_end"
s_kw_true:   .asciz "true"
s_kw_false:  .asciz "false"
s_len:       .asciz "len"
s_main:      .asciz "main"

sym_chars:   .asciz "+-*/%(){}[];:,=<>!.&|^~?'"

# Argument-register names in AT&T form (%rdi ...).
s_rdi: .asciz "%rdi"
s_rsi: .asciz "%rsi"
s_rdx: .asciz "%rdx"
s_rcx: .asciz "%rcx"
s_r8:  .asciz "%r8"
s_r9:  .asciz "%r9"

# Emitted-program instruction templates.  NOTE: the *output* of this
# compiler is AT&T-syntax asm (like runtime.s, so plain `as file.s`
# accepts it), even though pirbac.s itself is Intel syntax.
s_text:       .asciz ".text\n"
s_globl:      .asciz ".global "
s_prologue:   .asciz "    push %rbp\n    mov %rsp, %rbp\n    sub $"
s_prologue_digits: .asciz "                    "
s_prologue_suf: .asciz ", %rsp\n"
s_fallthrough: .asciz "    xor %eax, %eax\n    leave\n    ret\n"
s_leave_ret:  .asciz "    leave\n    ret\n"
s_mov_imm:    .asciz "    mov $"
s_mov_imm_suf: .asciz ", %rax\n"
s_mov_var:    .asciz "    mov -"
s_store_pre:  .asciz "    mov %rax, -"
s_store_rax:  .asciz "(%rbp)\n"
s_mov_pre:    .asciz "    mov "
s_comma_minus: .asciz ", -"
s_rbp_rax:    .asciz "(%rbp), %rax\n"
s_mov_rax_minus: .asciz "    mov %rax, -"
s_rsp_comma:  .asciz "(%rsp), "
s_rsp_r10:    .asciz "(%rsp), %r10\n"
s_mov_r10_rsp: .asciz "    mov %r10, "
s_rsp_nl:     .asciz "(%rsp)\n"
s_add_rsp_pre: .asciz "    add $"
s_sub_rsp_pre: .asciz "    sub $"
s_add_rsp_suf: .asciz ", %rsp\n"
s_rbracket_nl: .asciz "(%rbp), %rax\n"
s_rbracket_rcx: .asciz "(%rbp), %rcx\n"
s_push_rax:   .asciz "    push %rax\n"
s_mov_pop:    .asciz "    mov %rax, %rcx\n    pop %rax\n"
s_add:        .asciz "    add %rcx, %rax\n    jo _pirba_panic_overflow\n"
s_sub:        .asciz "    sub %rcx, %rax\n    jo _pirba_panic_overflow\n"
s_imul:       .asciz "    imul %rcx, %rax\n    jo _pirba_panic_overflow\n"
s_div:        .asciz "    cmp $-1, %rcx\n    jne 1f\n    movabs $-9223372036854775808, %rdx\n    cmp %rdx, %rax\n    je _pirba_panic_overflow\n1:\n    cqto\n    idiv %rcx\n"
s_mod:        .asciz "    cmp $-1, %rcx\n    jne 1f\n    movabs $-9223372036854775808, %rdx\n    cmp %rdx, %rax\n    je _pirba_panic_overflow\n1:\n    cqto\n    idiv %rcx\n    mov %rdx, %rax\n"
s_setl:       .asciz "    cmp %rcx, %rax\n    setl %al\n    movzbq %al, %rax\n"
s_setg:       .asciz "    cmp %rcx, %rax\n    setg %al\n    movzbq %al, %rax\n"
s_setle:      .asciz "    cmp %rcx, %rax\n    setle %al\n    movzbq %al, %rax\n"
s_setge:      .asciz "    cmp %rcx, %rax\n    setge %al\n    movzbq %al, %rax\n"
s_setb:       .asciz "    cmp %rcx, %rax\n    setb %al\n    movzbq %al, %rax\n"
s_seta:       .asciz "    cmp %rcx, %rax\n    seta %al\n    movzbq %al, %rax\n"
s_setbe:      .asciz "    cmp %rcx, %rax\n    setbe %al\n    movzbq %al, %rax\n"
s_setae:      .asciz "    cmp %rcx, %rax\n    setae %al\n    movzbq %al, %rax\n"
s_sete:       .asciz "    cmp %rcx, %rax\n    sete %al\n    movzbq %al, %rax\n"
s_setne:      .asciz "    cmp %rcx, %rax\n    setne %al\n    movzbq %al, %rax\n"
s_and:        .asciz "    and %rcx, %rax\n"
s_or:         .asciz "    or %rcx, %rax\n"
s_xor:        .asciz "    xor %rcx, %rax\n"
s_shl:        .asciz "    cmp $64, %rcx\n    jae _pirba_panic_shift\n    sal %cl, %rax\n"
s_shr:        .asciz "    cmp $64, %rcx\n    jae _pirba_panic_shift\n    sar %cl, %rax\n"
s_bitnot:     .asciz "    not %rax\n"
s_neg:        .asciz "    neg %rax\n    jo _pirba_panic_overflow\n"
s_not:        .asciz "    test %rax, %rax\n    sete %al\n    movzbq %al, %rax\n"
s_to_bool:    .asciz "    test %rax, %rax\n    setne %al\n    movzbq %al, %rax\n"
s_to_u8:      .asciz "    movzbq %al, %rax\n"
s_u8_check:   .asciz "    cmp $255, %rax\n    ja _pirba_panic_overflow\n"
s_xor_rax:    .asciz "    xor %eax, %eax\n"
s_mov_one:    .asciz "    mov $1, %rax\n"
s_label_pre:  .asciz ".Lpirba_"
s_jmp_label:  .asciz "    jmp .Lpirba_"
s_je_label:   .asciz "    test %rax, %rax\n    je .Lpirba_"
s_jge_label:  .asciz "    jge .Lpirba_"
s_inc_rax:    .asciz "    add $1, %rax\n    jo _pirba_panic_overflow\n"
s_cmp_rcx_rax: .asciz "    cmp %rcx, %rax\n"
s_jne_label:  .asciz "    test %rax, %rax\n    jne .Lpirba_"
s_cmp_imm:    .asciz "    cmp $"
s_cmpq_imm:   .asciz "    cmpq $"
s_comma_neg:  .asciz ", -"
s_rbp_nl:     .asciz "(%rbp)\n"
s_je_only:    .asciz "    je .Lpirba_"
s_nl:         .asciz "\n"
s_bounds_rax: .asciz ", %rax\n    jae _pirba_panic\n"
s_bounds_rcx: .asciz ", %rcx\n    jae _pirba_panic\n"
s_array_load_suf: .asciz "(%rbp,%rax,8), %rax\n"
s_array_store_suf: .asciz "(%rbp,%rcx,8)\n"
s_pop_rcx:    .asciz "    pop %rcx\n"
s_syscall:    .asciz "    pop %rdx\n    pop %rsi\n    pop %rdi\n    pop %rax\n    syscall\n"
s_syscall6:   .asciz "    pop %r9\n    pop %r8\n    pop %r10\n    pop %rdx\n    pop %rsi\n    pop %rdi\n    pop %rax\n    syscall\n"
s_lea_var:    .asciz "    lea -"
s_lea_neg:    .asciz "    lea -"
s_lea_rdi:    .asciz "(%rbp), %rdi\n"
s_call_pirba: .asciz "    call "
s_mov_rdx_imm: .asciz "    mov $"
s_mov_rdx_suf: .asciz ", %rdx\n"
s_store_rdx_pre: .asciz "    mov %rdx, -"
s_load_rdx_suf: .asciz "(%rbp), %rdx\n"
s_push_rdx:   .asciz "    push %rdx\n"
s_deref_rax:  .asciz "    mov (%rax), %rax\n"
s_store_deref_rcx: .asciz "    mov %rax, (%rcx)\n"
s_cmp_var_pre: .asciz "    cmp -"
s_slice_bounds_suf: .asciz "(%rbp), %rax\n    jae _pirba_panic\n"
s_slice_load_pre: .asciz "    mov -"
s_slice_load_suf: .asciz "(%rbp), %rcx\n    mov (%rcx,%rax,8), %rax\n"
s_slice_store_suf: .asciz "(%rbp), %rdx\n    mov %rax, (%rdx,%rcx,8)\n"
s_lea_elem_suf: .asciz "(%rbp,%rax,8), %rax\n"
s_lea_slice_elem_suf: .asciz "(%rbp), %rcx\n    lea (%rcx,%rax,8), %rax\n"
s_range_end_check: .asciz "    cmp %rax, %rcx\n    ja _pirba_panic\n    mov %rax, %rdx\n    sub %rcx, %rdx\n"
s_range_bounds_rax: .asciz ", %rax\n    ja _pirba_panic\n"
s_range_slice_bounds_suf: .asciz "(%rbp), %rax\n    ja _pirba_panic\n"
s_ptr_add:    .asciz "    lea (%rax,%rcx,8), %rax\n"
s_ptr_sub:    .asciz "    neg %rcx\n    lea (%rax,%rcx,8), %rax\n"
s_ptr_index_load: .asciz "    mov (%rcx,%rax,8), %rax\n"
s_ptr_index_store: .asciz "    mov %rax, (%rdx,%rcx,8)\n"
s_shl3_rax:   .asciz "    shl $3, %rax\n"
s_mov_rax_rcx: .asciz "    mov %rax, %rcx\n"
s_field_load_pre: .asciz "    mov "
s_field_load_suf: .asciz "(%rax), %rax\n"
s_field_store_pre: .asciz "    mov %rax, "
s_field_store_suf: .asciz "(%rcx)\n"
s_cmp_imm_rax: .asciz "    cmp $"
s_cmp_imm_rax_suf: .asciz ", %rax\n"
s_je_tag_label: .asciz "    je .Lpirba_"
s_pop_rdx:    .asciz "    pop %rdx\n"
s_pop_rax:    .asciz "    pop %rax\n"
s_underscore: .asciz "_"
s_range_ptr_suf: .asciz "(%rbp), %rax\n    lea (%rax,%rcx,8), %rax\n"
s_range_slice_ptr_suf: .asciz "(%rbp), %rax\n    lea (%rax,%rcx,8), %rax\n"
s_pop_pre:    .asciz "    pop "
s_call_pre:   .asciz "    call "
s_pad_sub:    .asciz "    sub $8, %rsp\n"
s_pad_add:    .asciz "    add $8, %rsp\n"
s_gnu_stack:  .asciz ".section .note.GNU-stack,\"\",@progbits\n"
s_rodata:     .asciz "    .section .rodata\n"
s_str_label:  .asciz ".Lstr_"
s_str_colon:  .asciz ":\n    .byte "
s_comma:      .asciz ","
s_newline:    .asciz "\n"
s_lea_str_pre: .asciz "    lea .Lstr_"
s_lea_fn_pre: .asciz "    lea "
s_lea_str_suf: .asciz "(%rip), %rax\n"
s_mov_len_rdx: .asciz "    mov $"
s_mov_len_rdx_suf: .asciz ", %rdx\n"
s_byte_load_pre: .asciz "    mov -"
s_byte_load_mid: .asciz "(%rbp), %rcx\n    movzbq (%rcx,%rax), %rax\n"

    .data
kw_table:
    .quad s_kw_fn, s_kw_let, s_kw_return, s_kw_if, s_kw_else
    .quad s_i64, s_kw_i32, s_kw_u8, s_kw_bool, s_kw_usize
    .quad s_kw_while, s_kw_mut, s_kw_break, s_kw_continue
    .quad s_kw_loop, s_kw_true, s_kw_false, s_kw_for, s_kw_in
    .quad s_kw_unsafe, s_kw_raw, s_kw_as
    .quad s_kw_struct, s_kw_enum, s_kw_match, s_kw_str, s_kw_const
    .quad s_kw_defer, s_kw_impl, s_kw_trait
arg_regs:
    .quad s_rdi, s_rsi, s_rdx, s_rcx, s_r8, s_r9

    .bss
src_buf:    .skip 262144
exp_buf:    .skip 262144
exp_len:    .skip 8
mod_path:   .skip 512
mod_name:   .skip 64
out_buf:    .skip 1048576
tok_name:   .skip 64
fn_name:    .skip 64
let_name:   .skip 64
save_name:  .skip 64
assign_name: .skip 64
borrow_name: .skip 64
type_name:  .skip 64
field_name: .skip 64
var_names:  .skip 8192          # 128 entries x 64 bytes
call_names: .skip 4096          # 64 nesting slots x 64 bytes
impl_prefix: .skip 64
method_self_off: .skip 8
method_self: .skip 8
tmp_name: .skip 64
defer_names: .skip 2048         # 32 x 64
defer_offs: .skip 256
defer_count: .skip 8
fn_names:   .skip 16384         # 256 functions x 64 bytes
var_offs:   .skip 1024           # 32 qwords
var_muts:   .skip 1024           # 32 qwords: 1 = mutable binding
var_kinds:  .skip 1024           # 32 qwords: 0=i64 1=array 2=&i64
                                # 3=&mut i64 4=&[i64] 5=&mut [i64]
var_lens:   .skip 1024           # 32 qwords: array length (1 for i64)
var_shared_borrows: .skip 1024   # active shared borrows of this place
var_mut_borrowed: .skip 1024     # 1 = an active &mut borrow exists
var_borrow_origin: .skip 1024    # place this reference borrows, or -1
var_borrow_mode: .skip 1024      # 0=none 1=shared 2=mutable
var_moved:  .skip 1024           # 1 = &mut moved away, unusable
fn_param_counts: .skip 2048     # 256 qwords
fn_param_kinds: .skip 32768     # 256 functions x 16 param kinds
fn_return_kinds: .skip 2048     # 256 qwords
fn_param_types: .skip 32768     # struct/enum type index per param
struct_names: .skip 1024        # 16 structs x 64-byte names
struct_field_counts: .skip 128  # 16 qwords
struct_field_names: .skip 32768 # 16 structs x 32 fields x 64 bytes
enum_names: .skip 1024          # 16 enums x 64-byte names
enum_variant_counts: .skip 128  # 16 qwords
enum_variant_names: .skip 8192  # 16 enums x 8 variants x 64 bytes
enum_variant_payload: .skip 1024 # 16x8 qwords: 1 = carries an i64
ref_type_stack: .skip 512       # saved ref_expected_type per call depth
temp_origins: .skip 512         # 64 temporary borrows
temp_modes: .skip 512
loop_starts: .skip 256          # 32 nested loops x start label
loop_ends:  .skip 256           # 32 nested loops x end label

in_path:    .skip 8
out_path:   .skip 8
in_fd:      .skip 8
out_fd:     .skip 8
src_len:    .skip 8
src_pos:    .skip 8
out_len:    .skip 8
tok_kind:   .skip 8
tok_val:    .skip 8
tok_pos:    .skip 8             # byte offset where the current token starts
pos_valid:  .skip 8             # 1 once the lexer has produced a token
depth:      .skip 8
var_count:  .skip 8
frame_slots: .skip 8
found:      .skip 8
found_mut:  .skip 8
found_kind: .skip 8
found_len:  .skip 8
found_index: .skip 8
type_kind:  .skip 8
type_len:   .skip 8
fn_count:   .skip 8
sig_index:  .skip 8
sig_param_count: .skip 8
expr_kind:  .skip 8
scalar_kind: .skip 8
expr_lit_val: .skip 8
call_cleanup_bytes: .skip 8
call_cleanup_slots: .skip 8
cast_suppressed: .skip 8
max_frame_slots: .skip 8
frame_patch_pos: .skip 8        # 1 while parsing `addr as *mut i64`
expr_origin: .skip 8
expr_mode:  .skip 8
ref_expected: .skip 8
ref_context: .skip 8             # 0=temporary borrow 1=let-owned
temp_depth: .skip 8
scope_i:    .skip 8
unsafe_depth: .skip 8
fn_return_kind: .skip 8
fn_return_type: .skip 8
sig_return_kind: .skip 8
struct_count: .skip 8
const_count: .skip 8
const_names: .skip 4096
const_kinds: .skip 512
const_values: .skip 512
found_const_kind: .skip 8
found_const_value: .skip 8
enum_count: .skip 8
decl_register: .skip 8
sig_param_type: .skip 8
ref_expected_type: .skip 8
let_mut:    .skip 8
let_kind:   .skip 8
let_len:    .skip 8
let_base:   .skip 8
call_depth: .skip 8
param_idx:  .skip 8
param_mut:  .skip 8
label_counter: .skip 8
loop_depth: .skip 8
str_pool:   .skip 65536
str_pool_len: .skip 8
str_count:  .skip 8
str_offsets: .skip 8192         # 1024 string literals
str_lens:   .skip 8192
tmp_off:    .skip 8
tmp_idx:    .skip 8
tmp_i:      .skip 8

    .section .note.GNU-stack,"",@progbits
