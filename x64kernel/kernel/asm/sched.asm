[section .text]
[bits 64]

extern current

; ============================================================
; switch_task(task_t* next)   ——  只做"换栈"
;
; 入参：rdi = 下一个要运行的任务
;
; 执行：
;   (1) current != NULL 时：current->rsp = rsp
;       （此时 rsp 已经指向 clock_handler_entry 里 push_all 之后的
;        栈顶；整个 push_all + CPU 压入的 rflags/cs/rip 都在
;        task->stack 上，相当于"完整现场已被保存"）
;   (2) current = next
;   (3) rsp = next->rsp
;
; 返回：ret 回到 clock_handler_entry 的 pop_all / iretq 路径
;
; task_t 字段偏移（与 task.h 中结构体定义一致）：
;   pid:0   name[32]:4   state:36   function:40
;   rsp:48   stack[...]:56
; ============================================================
global switch_task
switch_task:
    ; 保存旧任务的栈顶
    mov rax, [current]
    cmp rax, 0
    je .load_new
    mov [rax + 48], rsp       ; current->rsp = rsp

.load_new:
    ; current = next
    mov [current], rdi

    ; rsp = next->rsp
    mov rsp, [rdi + 48]

    ; 返回 clock_handler_entry，由它完成 pop_all + iretq
    ret