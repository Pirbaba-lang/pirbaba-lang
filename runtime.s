# runtime.s -- Ferrum runtime (x86-64 System V, Linux, no libc)
#
# `_start` is the real ELF entry point (the kernel jumps here).
# It aligns the stack, calls `main` (defined in generated code),
# and hands main's return value to the `exit` syscall.
# There is no allocator yet -- that comes later.

        .text
        .global _start
_start:
        mov     (%rsp), %rdi        # argc
        lea     8(%rsp), %rsi       # argv (array of char*)
        and     $-16, %rsp          # 16-byte stack alignment required by the ABI
        call    main                # %rax <- main(argc, argv) return value
        mov     %rax, %rdi          # exit code = main's return value (OS keeps low 8 bits)
        mov     $60, %rax           # SYS_exit
        syscall

# Panic: bounds-check failures jump here.  Prints a message to stderr
# and exits with status 1 (like a Rust panic, minus the unwinding).
        .global _ferro_panic
_ferro_panic:
        mov     $2, %rdi            # fd = stderr
        lea     panic_msg(%rip), %rsi
        mov     $(panic_end - panic_msg), %rdx
        mov     $1, %rax            # SYS_write
        syscall
        mov     $1, %rdi            # exit status 1
        mov     $60, %rax           # SYS_exit
        syscall

# Shift-count panic: << / >> with a count >= 64 or negative.
        .global _ferro_panic_shift
_ferro_panic_shift:
        mov     $2, %rdi
        lea     panic_shift_msg(%rip), %rsi
        mov     $(panic_shift_end - panic_shift_msg), %rdx
        mov     $1, %rax
        syscall
        mov     $1, %rdi
        mov     $60, %rax
        syscall

# Overflow panic: safe arithmetic (+ - * unary -, INT_MIN / -1)
# traps instead of wrapping silently.
        .global _ferro_panic_overflow
_ferro_panic_overflow:
        mov     $2, %rdi
        lea     panic_overflow_msg(%rip), %rsi
        mov     $(panic_overflow_end - panic_overflow_msg), %rdx
        mov     $1, %rax
        syscall
        mov     $1, %rdi
        mov     $60, %rax
        syscall

        .section .rodata
panic_msg:
        .ascii  "panic: array index out of bounds\n"
panic_end:
panic_shift_msg:
        .ascii  "panic: shift count out of range\n"
panic_shift_end:
panic_overflow_msg:
        .ascii  "panic: integer overflow\n"
panic_overflow_end:

        .section .note.GNU-stack,"",@progbits
