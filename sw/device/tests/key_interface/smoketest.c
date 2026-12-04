// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#include "hal/key_interface.h"
#include "hal/mocha.h"
#include <stdint.h>

static bool register_rw_test(key_interface_t key_interface)
{
    key_interface_key_t key = key_interface_key_read(key_interface);

    // Check that reset value should be all 0
    for (uint32_t i = 0; i < key_interface_num_words_per_key; ++i) {
        if (key.key[i] != 0ULL) {
            return false;
        }
    }

    // Write 0x55 bit pattern
    for (uint32_t i = 0; i < key_interface_num_words_per_key; ++i) {
        key.key[i] = 0x5555555555555555ULL;
    }

    key_interface_key_write(key_interface, key);

    // Read back 0x55 bit pattern
    key = key_interface_key_read(key_interface);

    for (uint32_t i = 0; i < key_interface_num_words_per_key; ++i) {
        if (key.key[i] != 0x5555555555555555ULL) {
            return false;
        }
    }

    // Write 0xAA bit pattern
    for (uint32_t i = 0; i < key_interface_num_words_per_key; ++i) {
        key.key[i] = 0xAAAAAAAAAAAAAAAAULL;
    }

    key_interface_key_write(key_interface, key);

    // Read back 0xAA bit pattern
    key = key_interface_key_read(key_interface);

    for (uint32_t i = 0; i < key_interface_num_words_per_key; ++i) {
        if (key.key[i] != 0xAAAAAAAAAAAAAAAAULL) {
            return false;
        }
    }

    // Write random key
    key.key[0] = 0x4F7EC043D070498BULL;
    key.key[1] = 0x7C9AD3E4F1B10538ULL;
    key.key[2] = 0xCE0DC8FE88218435ULL;
    key.key[3] = 0x0C5E1F85A45CCC11ULL;

    key_interface_key_write(key_interface, key);

    // Read back random key
    key = key_interface_key_read(key_interface);
    if (key.key[0] != 0x4F7EC043D070498BULL) {
        return false;
    }
    if (key.key[1] != 0x7C9AD3E4F1B10538ULL) {
        return false;
    }
    if (key.key[2] != 0xCE0DC8FE88218435ULL) {
        return false;
    }
    if (key.key[3] != 0x0C5E1F85A45CCC11ULL) {
        return false;
    }

    return true;
}

bool test_main()
{
    key_interface_t key_interface = mocha_system_key_interface();

    return register_rw_test(key_interface);
}
