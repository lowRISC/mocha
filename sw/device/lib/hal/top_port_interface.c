// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#include "hal/top_port_interface.h"
#include "hal/mmio.h"

top_port_interface_key_t top_port_interface_key_read(top_port_interface_t top_port_interface)
{
    top_port_interface_key_t key;
    for (uint32_t i = 0; i < top_port_interface_num_words_per_key; ++i) {
        key.key[i] = VOLATILE_READ(top_port_interface->key[i]);
    }
    return key;
}

void top_port_interface_key_write(top_port_interface_t top_port_interface,
                                  top_port_interface_key_t key)
{
    for (uint32_t i = 0; i < top_port_interface_num_words_per_key; ++i) {
        VOLATILE_WRITE(top_port_interface->key[i], key.key[i]);
    }
}

top_port_interface_rollback_counter_t
top_port_interface_rollback_counter_read(top_port_interface_t top_port_interface)
{
    top_port_interface_rollback_counter_t rollback_counter;
    for (uint32_t i = 0; i < top_port_interface_num_words_per_rollback_counter; ++i) {
        rollback_counter.rollback_counter[i] =
            VOLATILE_READ(top_port_interface->rollback_counter[i]);
    }
    return rollback_counter;
}
