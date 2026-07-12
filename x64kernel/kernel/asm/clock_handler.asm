[section .text]
[bits 64]

extern sched
extern current

; ============================================================
; clock_handler_entry  —  时钟中断统一入口
;
; 进入时 CPU 已经在当前栈上自动压入（高 -> 低）：
;   [rsp + 16]  rflags
;   [rsp +  8]  cs
;   [rsp +  0]  rip
;
; 接下来我们 push 15 个通用寄存器，形成完整的 "任务现场"。
; push_all 与 pop_all 顺序必须严格对称。
;
; 调度发生在 switch_task(next) 内部：它只做两件事——
;   (a) 如果 current 非空，把当前 rsp 写回 current->rsp
;   (b) rsp = next->rsp
; 保存和恢复 "具体寄存器内容" 的工作都由 push_all / pop_all 做。
; ============================================================
global clock_handler_entry
clock_handler_entry:
    ; ------ 1. push 所有通用寄存器（顺序：rax..rdi） ------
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

    ; ------ 2. 调用调度器（C 层） ------
    ; sched() 内部会更新 current，并 call switch_task(next)
    ; switch_task 完成 "换栈" 之后 ret 到 task_restore_context
    call sched

; ========================================================================
; task_restore_context —— 第一次调度的任务从 switch_task ret 到这里。
; 无论是 "从被中断上下文恢复" 还是 "第一次进入伪造的中断栈帧"，
; 都走相同的路径：pop 15 个寄存器 → 发 EOI → iretq。
; ========================================================================
global task_restore_context
task_restore_context:
    ; ------ 3. 恢复通用寄存器（与 push_all 反序） ------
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

    ; ------ 3.5 发送 EOI 到 8259A 主片，允许后续中断 ------
    mov al, 0x20
    out 0x20, al

    ; ------ 4. CPU 弹 rflags / cs / rip，回到被中断的代码 ------
    ; 第一次调度的任务，CPU 会弹出 rip=task_entry_stub，cs=0x08，rflags=IF=1
    iretq