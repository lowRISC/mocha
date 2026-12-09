// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#include "hal/mocha.h"
#include "hal/top_port_interface.h"
#include <stdint.h>

// Random key to drive to Mocha top
// Overwritten through sw_symbol_backdoor_overwrite() in top_chip_dv_top_port_interface_smoke_vseq.svh for UVM
volatile const uint64_t key_value[top_port_interface_num_words_per_key] = {
    0x4F7EC043D070498BULL, 0x7C9AD3E4F1B10538ULL, 0xCE0DC8FE88218435ULL, 0x0C5E1F85A45CCC11ULL
};

// Expected rollback counter value
// Overwritten through sw_symbol_backdoor_overwrite() in top_chip_dv_top_port_interface_smoke_vseq.svh for UVM
volatile const uint64_t
    rollback_counter_value[top_port_interface_num_words_per_rollback_counter] = {
        // All 80 bits set, same as the tie-off.
        0xFFFFFFFFFFFFFFFFULL, 0xFFFFULL
    };

static bool register_rw_test(top_port_interface_t top_port_interface)
{
    // Check that rollback counter is all 1
    top_port_interface_rollback_counter_t rollback_counter =
        top_port_interface_rollback_counter_read(top_port_interface);

    for (uint32_t i = 0; i < top_port_interface_num_words_per_rollback_counter; ++i) {
        if (rollback_counter.rollback_counter[i] != rollback_counter_value[i]) {
            return false;
        }
    }

    // Check that key reset value should be all 0
    top_port_interface_key_t key = top_port_interface_key_read(top_port_interface);

    for (uint32_t i = 0; i < top_port_interface_num_words_per_key; ++i) {
        if (key.key[i] != 0ULL) {
            return false;
        }
    }

    // Write 0x55 bit pattern key
    for (uint32_t i = 0; i < top_port_interface_num_words_per_key; ++i) {
        key.key[i] = 0x5555555555555555ULL;
    }

    top_port_interface_key_write(top_port_interface, key);

    // Read back 0x55 bit pattern key
    key = top_port_interface_key_read(top_port_interface);

    for (uint32_t i = 0; i < top_port_interface_num_words_per_key; ++i) {
        if (key.key[i] != 0x5555555555555555ULL) {
            return false;
        }
    }

    // Write 0xAA bit pattern key
    for (uint32_t i = 0; i < top_port_interface_num_words_per_key; ++i) {
        key.key[i] = 0xAAAAAAAAAAAAAAAAULL;
    }

    top_port_interface_key_write(top_port_interface, key);

    // Read back 0xAA bit pattern key
    key = top_port_interface_key_read(top_port_interface);

    for (uint32_t i = 0; i < top_port_interface_num_words_per_key; ++i) {
        if (key.key[i] != 0xAAAAAAAAAAAAAAAAULL) {
            return false;
        }
    }

    // Write random key
    for (uint32_t i = 0; i < top_port_interface_num_words_per_key; ++i) {
        key.key[i] = key_value[i];
    }

    top_port_interface_key_write(top_port_interface, key);

    // Read back random key
    key = top_port_interface_key_read(top_port_interface);
    for (uint32_t i = 0; i < top_port_interface_num_words_per_key; ++i) {
        if (key.key[i] != key_value[i]) {
            return false;
        }
    }

    // Check that rollback counter is still all 1
    rollback_counter = top_port_interface_rollback_counter_read(top_port_interface);

    for (uint32_t i = 0; i < top_port_interface_num_words_per_rollback_counter; ++i) {
        if (rollback_counter.rollback_counter[i] != rollback_counter_value[i]) {
            return false;
        }
    }

    return true;
}

bool test_main()
{
    top_port_interface_t top_port_interface = mocha_system_top_port_interface();

    return register_rw_test(top_port_interface);
}
