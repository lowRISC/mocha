// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
// Auto-generated: 'util/rdlgenerator.py gen-device-headers build/rdl/rdl.json sw/device/lib/hal/autogen'

#pragma once

#include <stdbool.h>
#include <stdint.h>

typedef struct [[gnu::aligned(4)]] {
    uint32_t placeholder : 1;
    uint32_t : 31;
} top_port_interface_placeholder;

typedef volatile struct [[gnu::aligned(4)]] top_port_interface_memory_layout {
    /* top_port_interface.key (0x0-0x18) */
    uint64_t key[4];

    /* top_port_interface.rollback_counter (0x20-0x28) */
    const uint64_t rollback_counter[2];

    /* top_port_interface.placeholder (0x30) */
    const top_port_interface_placeholder placeholder;
} *top_port_interface_t;

_Static_assert(__builtin_offsetof(struct top_port_interface_memory_layout, placeholder) == 0x30ul,
               "incorrect register placeholder offset");
_Static_assert(__builtin_offsetof(struct top_port_interface_memory_layout, key) == 0x0ul,
               "incorrect register window key offset");
_Static_assert(__builtin_offsetof(struct top_port_interface_memory_layout, rollback_counter) ==
                   0x20ul,
               "incorrect register window rollback_counter offset");

_Static_assert(sizeof(top_port_interface_placeholder) == sizeof(uint32_t),
               "register type top_port_interface_placeholder is not register sized");
