// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Reach the debug module from the CPU: read the entry points of the debug ROM, then write the data
// registers and read them back. The offsets come from the debug memory map in
// hw/vendor/pulp_riscv_dbg/doc/debug-system.md.

#include "hal/mmio.h"
#include "hal/mocha.h"
#include "hal/uart.h"
#include "runtime/print.h"
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

enum : size_t {
    data_offset = 0x380u,
    halt_offset = 0x800u,
    num_rom_entries = 6u,
};

static const uint32_t nop_insn = 0x00000013u;
// Opcode and destination register of a jal zero
static const uint32_t jal_zero_mask = 0x00000fffu;
static const uint32_t jal_zero_insn = 0x0000006fu;

// The debug ROM starts at HaltAddress with one entry point per doubleword, each a jal zero to its
// handler followed by a nop. The jump offsets change whenever the ROM is regenerated, so only the
// opcode, the destination register and the nop are compared.
static bool rom_test(uart_t console, void *debug_module)
{
    bool passed = true;

    for (size_t i = 0u; i < num_rom_entries; i++) {
        size_t offset = halt_offset + i * sizeof(uint64_t);
        uint64_t read = DEV_READ64((uint8_t *)debug_module + offset);
        uint32_t low = (uint32_t)read;
        uint32_t high = (uint32_t)(read >> 32);

        if ((low & jal_zero_mask) != jal_zero_insn || high != nop_insn) {
            uprintf(console, "Debug ROM offset 0x%lx: read 0x%lx, expected a jal zero and a nop\n",
                    (unsigned long)offset, (unsigned long)read);
            passed = false;
        }
    }
    return passed;
}

// No debugger has set dmcontrol.dmactive, so the debug module holds all its registers at their
// reset values and data0 and data1 read 0 whatever the CPU writes. A write that landed in a memory
// would read back. One doubleword write covers both data registers.
static bool data_test(uart_t console, void *debug_module)
{
    uint8_t *data = (uint8_t *)debug_module + data_offset;
    uint64_t read;

    DEV_WRITE64(data, 0x0123456789abcdefull);
    read = DEV_READ64(data);
    if (read != 0u) {
        uprintf(console, "Debug data registers: read 0x%lx, expected 0\n", (unsigned long)read);
        return false;
    }
    return true;
}

bool test_main(uart_t console)
{
    void *debug_module = mocha_system_debug_module();
    bool passed = true;

    // Run the data check after a ROM mismatch too. A bus error still ends the test in the exception
    // handler.
    passed &= rom_test(console, debug_module);
    passed &= data_test(console, debug_module);
    return passed;
}
