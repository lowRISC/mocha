// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// CVA6 integration smoke test. The boot ROM has already run and jumped to this test in DRAM. Write
// and read back AXI SRAM, store dram_store_value to dram_word and push it out of the D-cache, then
// take an environment call exception and a machine timer interrupt.

#include "boot/trap.h"
#include "builtin.h"
#include "hal/hart.h"
#include "hal/mocha.h"
#include "hal/timer.h"
#include "hal/uart.h"
#include "runtime/print.h"
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define SRAM_TEST_WORDS (8u)

// mcause of an environment call from M-mode
#define CAUSE_ECALL_M (11u)

// Overwritten through sw_symbol_backdoor_overwrite() in top_chip_dv_cva6_smoke_vseq.svh, which
// reads dram_word through the DRAM backdoor once SW has passed
volatile const uint64_t dram_store_value = 0x0123456789abcdefull;
volatile uint64_t dram_word = 0u;

static volatile timer_t timer = NULL;
static volatile bool ecall_taken = false;
static volatile bool timer_irq_taken = false;

// The ecall that test_main takes, labelled in its inline assembly
extern const char cva6_smoke_ecall[];

static bool sram_test(uart_t console)
{
    volatile uint64_t *sram = mocha_system_sram();

    for (size_t i = 0u; i < SRAM_TEST_WORDS; i++) {
        sram[i] = ~(uint64_t)i ^ dram_store_value;
    }
    for (size_t i = 0u; i < SRAM_TEST_WORDS; i++) {
        uint64_t exp = ~(uint64_t)i ^ dram_store_value;
        if (sram[i] != exp) {
            uprintf(console, "SRAM word %x: expected 0x%lx, got 0x%lx\n", (unsigned)i, exp,
                    sram[i]);
            return false;
        }
    }
    return true;
}

bool test_main(uart_t console)
{
    if (!sram_test(console)) {
        return false;
    }

    // The D-cache writes back, and a fence makes it write its dirty lines to memory
    dram_word = dram_store_value;
    asm volatile("fence rw, rw" ::: "memory");

    asm volatile(".global cva6_smoke_ecall\n"
                 "cva6_smoke_ecall: ecall\n" ::
                     : "memory");
    if (!ecall_taken) {
        uprintf(console, "Execution went past the ecall without a trap\n");
        return false;
    }

    timer = mocha_system_timer();
    timer_init(timer);
    hart_global_interrupt_enable_set(false);
    hart_interrupt_enable_write(interrupt_machine_timer);
    timer_interrupt_enable_write(timer, true);
    timer_enable_write(timer, true);
    timer_schedule_in_us(timer, 10u);
    WAIT_FOR_CONDITION_PREEMPTABLE(timer_irq_taken);
    return true;
}

bool test_exception_handler(struct trap_registers *regs, struct trap_context *context)
{
    (void)regs;
    // mepc must point at the ecall itself, and the handler returns to the instruction after it
    if (context->cause == CAUSE_ECALL_M && context->epc == (uintptr_t)cva6_smoke_ecall) {
        context->epc += 4;
        ecall_taken = true;
        return true;
    }
    return false;
}

bool test_interrupt_handler(enum interrupt interrupt)
{
    if (interrupt == interrupt_machine_timer) {
        timer_interrupt_clear(timer);
        timer_irq_taken = true;
        return true;
    }
    return false;
}
