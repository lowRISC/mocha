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
} key_interface_placeholder;

typedef volatile struct [[gnu::aligned(4)]] key_interface_memory_layout {
    /* key_interface.key (0x0-0x18) */
    uint64_t key[4];

    /* key_interface.placeholder (0x20) */
    const key_interface_placeholder placeholder;
} *key_interface_t;

_Static_assert(__builtin_offsetof(struct key_interface_memory_layout, placeholder) == 0x20ul,
               "incorrect register placeholder offset");
_Static_assert(__builtin_offsetof(struct key_interface_memory_layout, key) == 0x0ul,
               "incorrect register window key offset");

_Static_assert(sizeof(key_interface_placeholder) == sizeof(uint32_t),
               "register type key_interface_placeholder is not register sized");
