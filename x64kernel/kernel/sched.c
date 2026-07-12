//
// Created by ziya on 2023/7/9.
//
// 调度器：从 tasks[] 中挑一个 TASK_READY 的任务，
// 调用 switch_task(next) 切栈，由时钟中断入口
// 的 pop_all + iretq 统一恢复现场。
//

#include "../include/kernel.h"
#include "../include/task.h"

extern task_t* tasks[NR_TASKS];

task_t* current = NULL;    // 当前运行任务；NULL = 还在内核主循环

/* ============================================================
 * find_ready_task：从 tasks[] 中找第一个 TASK_READY
 * ============================================================ */
static task_t* find_ready_task() {
    for (int i = 0; i < NR_TASKS; ++i) {
        task_t* task = tasks[i];
        if (task == NULL)             continue;
        if (task->state != TASK_READY) continue;
        return task;
    }
    return NULL;
}

/* ============================================================
 * sched：主调度函数（由 clock_handler_entry 或 task_exit 调用）
 * ============================================================ */
void sched() {
    // 1. 当前任务若在 RUNNING，先降级为 READY
    if (current != NULL && current->state == TASK_RUNNING) {
        current->state = TASK_READY;
    }

    // 2. 挑一个就绪任务
    task_t* next = find_ready_task();
    if (next == NULL) {
        printk("sched: no ready task.\n");
        return;
    }

    // 3. 置 RUNNING，切栈
    next->state = TASK_RUNNING;
    switch_task(next);
}