//
// Created by ziya on 2023/7/9.
//

#include "../include/task.h"
#include "../include/kernel.h"
#include "../include/mm.h"
#include "../include/assert.h"
#include "../include/string.h"

/* ============== 全局数据 ============== */

extern task_t* current;     // 当前运行任务（定义在 sched.c）
task_t* tasks[NR_TASKS] = {0};

// 由 clock_handler.asm 中的 task_restore_context 提供：
// switch_task 切栈后 ret 到此，完成 pop_all + EOI + iretq
extern void task_restore_context();

/* ============== 示例任务 ============== */

void* idle_task1(void* arg) {
    for (int i = 0; i < 100000; ++i) {
        asm volatile("cli");
        printk("idle_task1:%d\n", i);
        asm volatile("sti");
    }
    return 0;
}

void* idle_task2(void* arg) {
    for (int i = 0; i < 100000; ++i) {
        asm volatile("cli");
        printk("idle_task2:%d\n", i);
        asm volatile("sti");
    }
    return 0;
}

/* ============================================================
 * task_entry_stub
 *
 * 第一次被调度的任务，iretq 会把 rip 弹到这里。
 * 这里开中断并调用真正的任务函数；任务函数返回后走
 * task_exit 主动再调度一次。
 * ============================================================ */
void task_entry_stub() {
    asm volatile("sti");

    task_t* self = current;
    assert(self && self->function);

    void* ret = self->function(NULL);

    task_exit(self, (int)(long long)ret);

    while (1) {
        asm volatile("hlt");
    }
}

/* ============== 工具函数 ============== */

static int find_empty_process() {
    for (int i = 0; i < NR_TASKS; ++i) {
        if (tasks[i] == NULL) {
            return i;
        }
    }

    printk("no valid pid\n");
    return -1;
}

/* ============================================================
 * task_create
 *
 * 为任务分配空间，并在其自己的内核栈顶部伪造一份"中断栈帧"：
 *
 *   高地址 (stack + TASK_STACK_SIZE)
 *      [ss]       <-- null selector
 *      [rsp_new]  <-- 新 rsp = 栈顶
 *      [rflags]   <-- 伪造的 CPU 压入值 (IF=1)
 *      [cs]       <-- 伪造的 CPU 压入值 (0x08)
 *      [rip]      <-- 指向 task_entry_stub
 *      [rax..rdi] <-- 15 个通用寄存器（首次进入全 0）
 *      [retaddr]  <-- switch_task 的 ret 会弹到此地址 → task_restore_context
 *   低地址  <-- task->rsp 指向这里
 *
 * 这样，switch_task(next) 把 rsp 切到这里后，ret 跳转到
 * task_restore_context，由它做 pop_all + EOI + iretq，于是看起来
 * 就像是"新任务从一次中断中恢复过来"一样。
 * ============================================================ */
task_t* task_create(task_fun_t fun, char* name) {
    task_t* task = kmalloc(sizeof(task_t));
    assert(task != NULL);
    memset(task, 0, sizeof(task_t));
    // 1. 基础信息
    task->pid = find_empty_process();
    assert(task->pid >= 0 && task->pid < NR_TASKS);
    tasks[task->pid] = task;

    task->state    = TASK_INIT;
    task->function = fun;
    strcpy(task->name, name);

    // 2. 构造伪中断栈帧（从高地址向低地址填充）
    unsigned long stack_top = (unsigned long)(task->stack + TASK_STACK_SIZE);
    stack_top &= ~0xFUL;   // 16 字节对齐

    // ★ 新增 1: ss（64-bit mode 下可以用 null selector 0，也可以用 kernel data selector）
    stack_top -= 8;
    *(unsigned long*)stack_top = 0x0;        // ss = null selector

    // ★ 新增 2: rsp_new（CPU 会把这个值加载到 rsp；给一个合理的栈顶地址即可）
    //   // 使用 stack 数组的上界（stack_top 之前的位置，保证在合法范围内）
    stack_top -= 8;
    *(unsigned long*)stack_top = (unsigned long)(task->stack + TASK_STACK_SIZE);  // 新 rsp = 栈顶
    
    // 2.1 CPU 压入的 3 个 qword: rflags / cs / rip
    stack_top -= 8;
    *(unsigned long*)stack_top = 0x202; // rflags: IF=1

    stack_top -= 8;
    *(unsigned long*)stack_top = 0x18;        // cs

    stack_top -= 8;
    *(unsigned long*)stack_top = (unsigned long)task_entry_stub;

    // 2.2 push_all 的 15 个通用寄存器
    //     顺序：rax rbx rcx rdx rsi rbp r8 r9 r10 r11 r12 r13 r14 r15 rdi
    for (int i = 0; i < 15; ++i) {
        stack_top -= 8;
        *(unsigned long*)stack_top = 0;
    }

    // 2.3 ★关键修复★: 在 15 个寄存器之下额外压入 "switch_task 的返回地址"
    //     switch_task 的最后一条指令是 ret，它会从 rsp 弹出 8 字节作为新的 rip。
    //     我们让它弹到 task_restore_context，从而执行 pop_all + EOI + iretq。
    stack_top -= 8;
    *(unsigned long*)stack_top = (unsigned long)task_restore_context;

    // 3. task->rsp 指向 "返回地址" 的位置（即 switch_task ret 时 rsp 的位置）
    task->rsp = (int64)stack_top;

    // 4. 进入就绪队列
    task->state = TASK_READY;
    return task;
}

/* ============== 任务退出 ============== */

void task_exit(task_t* task, int exit_code) {
    assert(task != NULL);

    for (int i = 0; i < NR_TASKS; ++i) {
        if (tasks[i] == task) {
            printk("task exit: %s\n", task->name);
            tasks[i] = NULL;
            break;
        }
    }

    task->state     = TASK_DIED;
    task->exit_code = exit_code;

    // 必须主动切走，否则当前任务永远不会再被调度
    sched();

    while (1) {
        asm volatile("hlt");
    }
}

/* ============== 初始化 ============== */

void task_init() {
    task_create(idle_task1, "idle_task1");
    task_create(idle_task2, "idle_task2");
}