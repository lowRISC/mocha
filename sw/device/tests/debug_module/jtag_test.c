// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Give a JTAG debugger a register to find: hold jtag_gpr_value in t6, and in no other register,
// until the debugger halts the hart, reads t6, writes the complement into it and resumes the hart.

#include "builtin.h"
#include "hal/uart.h"
#include "test_framework/dv_log.h"
#include <stdbool.h>
#include <stdint.h>

// Overwritten through sw_symbol_backdoor_overwrite() in top_chip_dv_rv_dm_jtag_vseq.svh
volatile const uint64_t jtag_gpr_value = 0x0123456789abcdefull;

bool test_main(uart_t console)
{
    (void)console;

    // The vseq starts on JTAG once this message arrives, so the hart reaches the loop below long
    // before the debugger halts it
    DV_LOG_INFO("Waiting for the debugger");

    uint64_t value = jtag_gpr_value;

    // Move the value into t6 and clear the register it came in, so that no other register holds it,
    // and keep its complement in t5. The loop only ends once the debugger has written all 64 bits
    // of the complement into t6. t6 is cleared after the loop, so only a halt inside the loop finds
    // the value there.
    asm volatile("mv t6, %0\n"
                 "not t5, t6\n"
                 "li %0, 0\n"
                 "1: bne t6, t5, 1b\n"
                 "li t6, 0\n"
                 : "+r"(value)
                 :
                 : "t5", "t6");
    return true;
}
