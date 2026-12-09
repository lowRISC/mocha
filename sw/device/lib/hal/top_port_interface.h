// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#pragma once

#include "autogen/top_port_interface.h"
#include <stdint.h>

// Constants
enum : uint32_t {
    top_port_interface_num_words_per_key = (256u / 64u),
    top_port_interface_num_words_per_rollback_counter = ((80u + 64u - 1u) / 64u),
};

// Type for a 256-bit key
typedef struct [[gnu::aligned(8)]] {
    uint64_t key[top_port_interface_num_words_per_key];
} top_port_interface_key_t;

// Type for a rollback counter
typedef struct [[gnu::aligned(8)]] {
    uint64_t rollback_counter[top_port_interface_num_words_per_rollback_counter];
} top_port_interface_rollback_counter_t;

top_port_interface_key_t top_port_interface_key_read(top_port_interface_t top_port_interface);
void top_port_interface_key_write(top_port_interface_t top_port_interface,
                                  top_port_interface_key_t key);
top_port_interface_rollback_counter_t
top_port_interface_rollback_counter_read(top_port_interface_t top_port_interface);
