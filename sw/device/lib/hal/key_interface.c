// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#include "hal/key_interface.h"
#include "hal/mmio.h"

key_interface_key_t key_interface_key_read(key_interface_t key_interface)
{
    key_interface_key_t key;
    for (uint32_t i = 0; i < key_interface_num_words_per_key; ++i) {
        key.key[i] = VOLATILE_READ(key_interface->key[i]);
    }
    return key;
}

void key_interface_key_write(key_interface_t key_interface, key_interface_key_t key)
{
    for (uint32_t i = 0; i < key_interface_num_words_per_key; ++i) {
        VOLATILE_WRITE(key_interface->key[i], key.key[i]);
    }
}
