// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#pragma once

#include "autogen/key_interface.h"
#include <stdint.h>

// Constants
enum : uint32_t {
    key_interface_num_words_per_key = (256u / 64u),
};

// Type for a 256-bit key
typedef struct [[gnu::aligned(8)]] {
    uint64_t key[key_interface_num_words_per_key];
} key_interface_key_t;

key_interface_key_t key_interface_key_read(key_interface_t key_interface);
void key_interface_key_write(key_interface_t key_interface, key_interface_key_t key);
