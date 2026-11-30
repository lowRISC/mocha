// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// What the ROM window returns for this build's bootrom image. Tests using it also link
// bootrom_ref.c and bootrom_image.S.

#pragma once

#include "hal/uart.h"
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

enum : size_t {
    rom_size = 0x8000u,
    // Software cannot read the digest at the top of the ROM through the ROM window
    rom_digest_words = 8u,
    rom_readable_size = rom_size - rom_digest_words * sizeof(uint32_t),
};

// Check that the image holds at least one byte and fits below the digest
bool rom_image_size_check(uart_t console);

// The value of a load of width bytes at offset in the ROM window
uint64_t rom_expected_value(size_t offset, size_t width);
