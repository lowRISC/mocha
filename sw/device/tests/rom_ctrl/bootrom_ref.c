// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#include "bootrom_ref.h"
#include "hal/uart.h"
#include "runtime/print.h"
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// From bootrom_image.S
extern const uint8_t rom_ctrl_bootrom_image[];
extern const uint64_t rom_ctrl_bootrom_image_size;

bool rom_image_size_check(uart_t console)
{
    if (rom_ctrl_bootrom_image_size == 0u || rom_ctrl_bootrom_image_size > rom_readable_size) {
        uprintf(console, "Bootrom image size 0x%lx, expected 0x1 to 0x%lx bytes\n",
                (unsigned long)rom_ctrl_bootrom_image_size, (unsigned long)rom_readable_size);
        return false;
    }
    return true;
}

// The ROM image is zero-padded up to the digest
static uint8_t rom_expected_byte(size_t offset)
{
    if (offset < rom_ctrl_bootrom_image_size) {
        return rom_ctrl_bootrom_image[offset];
    }
    return 0u;
}

// ROM loads are little-endian
uint64_t rom_expected_value(size_t offset, size_t width)
{
    uint64_t value = 0u;

    for (size_t i = width; i > 0u; i--) {
        value = (value << 8u) | rom_expected_byte(offset + i - 1u);
    }
    return value;
}
