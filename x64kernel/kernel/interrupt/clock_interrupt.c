//
// Created by ziya on 2023/7/9.
//
#include "../../include/idt.h"
#include "../../include/kernel.h"
#include "../../include/task.h"

void clock_interrupt_handler() {
    sched();
}