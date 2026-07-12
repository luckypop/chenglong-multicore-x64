//
// Created by ziya on 2023/7/9.
//

#ifndef ZIYA_MULTI_CORE_OS_X64_TASK_H
#define ZIYA_MULTI_CORE_OS_X64_TASK_H

#include "types.h"

// 进程上限
#define NR_TASKS 64

// 每个任务独立内核栈大小
#define TASK_STACK_SIZE 2048

typedef void* (*task_fun_t)(void*);

typedef enum task_state_t {
    TASK_INIT,
    TASK_RUNNING,
    TASK_READY,
    TASK_BLOCKED,
    TASK_SLEEPING,
    TASK_WAITING,
    TASK_DIED,
} task_state_t;

/*
 * task_t：每个任务一条记录
 *   pid       : 进程 id（0..NR_TASKS-1）
 *   name[32]  : 调试用名称
 *   state     : 运行状态
 *   function  : 任务入口函数（第一次调度时从此地址开始执行）
 *   rsp       : 任务被换出时的栈顶指针。上下文（全部寄存器 + rflags/cs/rip）
 *               都保存在 task->stack 上，rsp 就指向"最后一次 push 之后"的位置。
 *   stack[]   : 任务独立的内核栈（低地址 -> 高地址，栈向低方向增长）
 *   exit_code : 任务退出时的返回码
 *
 * 说明：不再使用独立的 context 结构体。
 *      "上下文" 就是 task->stack 上从 rsp 开始往上的一串 qword，
 *      结构与时钟中断发生时 push_all 之后的栈完全一致。
 */
typedef struct task_t {
    int             pid;
    char            name[32];
    task_state_t    state;
    task_fun_t      function;
    int64           rsp;
    unsigned char   stack[TASK_STACK_SIZE];
    int             exit_code;
} __attribute__((packed)) task_t;

/* ================== 对外接口 ================== */

task_t* task_create(task_fun_t fun, char *name);
void    task_exit  (task_t* task, int exit_code);
void    task_init  ();
void    sched      ();

/* 由汇编实现，C 层 sched() 调用 */
extern void switch_task(task_t* next);

#endif // ZIYA_MULTI_CORE_OS_X64_TASK_H
