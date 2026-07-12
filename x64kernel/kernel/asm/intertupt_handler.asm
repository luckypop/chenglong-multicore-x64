[section .text]
[bits 64]

extern clock_interrupt_handler
extern keymap_handler
extern exception_handler
extern rtc_interrupt_handler

global rtc_handler_entry
rtc_handler_entry:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    push rdi

    call rtc_interrupt_handler

    ; 发送 EOI 到从片和主片（RTC 在从片 IRQ1）
    mov al, 0x20
    out 0xa0, al
    out 0x20, al

    pop rdi
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rbp
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    iretq

global keymap_handler_entry
keymap_handler_entry:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    push rdi

    mov rdi, 0x21
    call keymap_handler

    ; 发送 EOI 到主片（键盘在主片 IRQ1）
    mov al, 0x20
    out 0x20, al

    pop rdi
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rbp
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    iretq

; ========================================================================
; 进入异常时的栈结构（无错误码）:
;   rsp + 16  rflags
;   rsp + 8   cs
;   rsp + 0   rip
;
; 进入异常时的栈结构（有错误码）:
;   rsp + 24  rflags
;   rsp + 16  cs
;   rsp + 8   rip
;   rsp + 0   error_code
;
; 带错误码的异常: #8(DF), #10(TS), #11(NP), #12(SS), #13(GP), #14(PF), #17(AC), #21(CP)
; ========================================================================

; 无错误码的异常处理
%macro INTERRUPT_HANDLER 1
global interrupt_handler_%1
interrupt_handler_%1:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    push rdi

    ; 此时栈：15 个寄存器 + rip + cs + rflags
    ; rsi = esp（指向当前栈顶）
    ; rdx = rip   = [rsp + 15*8]
    ; rcx = cs    = [rsp + 16*8]
    ; r8  = rflags = [rsp + 17*8]
    mov r8, [rsp + 8 * 17]
    mov rcx, [rsp + 8 * 16]
    mov rdx, [rsp + 8 * 15]
    mov rsi, rsp
    mov rdi, %1
    call exception_handler

    pop rdi
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rbp
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    iretq
%endmacro

; 有错误码的异常处理：先把 error_code 当作一个额外的参数或打印信息
%macro INTERRUPT_HANDLER_ERRCODE 1
global interrupt_handler_%1
interrupt_handler_%1:
    ; error_code 已经在 rsp 上（由 CPU 压入），把它当作额外参数
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    push rdi

    ; 此时栈：15 个寄存器 + error_code + rip + cs + rflags
    ; rdx = rip   = [rsp + 16*8]
    ; rcx = cs    = [rsp + 17*8]
    ; r8  = rflags = [rsp + 18*8]
    mov r8, [rsp + 8 * 18]
    mov rcx, [rsp + 8 * 17]
    mov rdx, [rsp + 8 * 16]
    mov rsi, rsp
    mov rdi, %1
    call exception_handler

    pop rdi
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rbp
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    add rsp, 8        ; 丢弃 error_code，让 iretq 能正确弹 rflags/cs/rip
    iretq
%endmacro

INTERRUPT_HANDLER 0x00          ; divide by zero (no error code)
INTERRUPT_HANDLER 0x01          ; debug (no error code)
INTERRUPT_HANDLER 0x02          ; non maskable interrupt (no error code)
INTERRUPT_HANDLER 0x03          ; breakpoint (no error code)

INTERRUPT_HANDLER 0x04          ; overflow (no error code)
INTERRUPT_HANDLER 0x05          ; bound range exceeded (no error code)
INTERRUPT_HANDLER 0x06          ; invalid opcode (no error code)
INTERRUPT_HANDLER 0x07          ; device not available (no error code)

INTERRUPT_HANDLER_ERRCODE 0x08  ; double fault (HAS error code)
INTERRUPT_HANDLER 0x09          ; coprocessor segment overrun (no error code)
INTERRUPT_HANDLER_ERRCODE 0x0a  ; invalid TSS (HAS error code)
INTERRUPT_HANDLER_ERRCODE 0x0b  ; segment not present (HAS error code)

INTERRUPT_HANDLER_ERRCODE 0x0c  ; stack segment fault (HAS error code)
INTERRUPT_HANDLER_ERRCODE 0x0d  ; general protection fault (HAS error code)
INTERRUPT_HANDLER_ERRCODE 0x0e  ; page fault (HAS error code)
INTERRUPT_HANDLER 0x0f          ; reserved (no error code)

INTERRUPT_HANDLER 0x10          ; x87 floating point exception (no error code)
INTERRUPT_HANDLER_ERRCODE 0x11  ; alignment check (HAS error code)
INTERRUPT_HANDLER 0x12          ; machine check (no error code)
INTERRUPT_HANDLER 0x13          ; SIMD Floating-Point Exception (no error code)

INTERRUPT_HANDLER 0x14          ; Virtualization Exception (no error code)
INTERRUPT_HANDLER_ERRCODE 0x15  ; Control Protection Exception (HAS error code)

INTERRUPT_HANDLER 0x16          ; reserved
INTERRUPT_HANDLER 0x17          ; reserved
INTERRUPT_HANDLER 0x18          ; reserved
INTERRUPT_HANDLER 0x19          ; reserved
INTERRUPT_HANDLER 0x1a          ; reserved
INTERRUPT_HANDLER 0x1b          ; reserved
INTERRUPT_HANDLER 0x1c          ; reserved
INTERRUPT_HANDLER 0x1d          ; reserved
INTERRUPT_HANDLER 0x1e          ; reserved
INTERRUPT_HANDLER 0x1f          ; reserved

global interrupt_handler_table
interrupt_handler_table:
    dq interrupt_handler_0x00
    dq interrupt_handler_0x01
    dq interrupt_handler_0x02
    dq interrupt_handler_0x03
    dq interrupt_handler_0x04
    dq interrupt_handler_0x05
    dq interrupt_handler_0x06
    dq interrupt_handler_0x07
    dq interrupt_handler_0x08
    dq interrupt_handler_0x09
    dq interrupt_handler_0x0a
    dq interrupt_handler_0x0b
    dq interrupt_handler_0x0c
    dq interrupt_handler_0x0d
    dq interrupt_handler_0x0e
    dq interrupt_handler_0x0f
    dq interrupt_handler_0x10
    dq interrupt_handler_0x11
    dq interrupt_handler_0x12
    dq interrupt_handler_0x13
    dq interrupt_handler_0x14
    dq interrupt_handler_0x15
    dq interrupt_handler_0x16
    dq interrupt_handler_0x17
    dq interrupt_handler_0x18
    dq interrupt_handler_0x19
    dq interrupt_handler_0x1a
    dq interrupt_handler_0x1b
    dq interrupt_handler_0x1c
    dq interrupt_handler_0x1d
    dq interrupt_handler_0x1e
    dq interrupt_handler_0x1f