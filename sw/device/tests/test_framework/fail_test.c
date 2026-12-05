// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Report a failure, which top_chip_dv_test_framework_fail_vseq.svh expects the testbench to catch

#include "hal/uart.h"
#include <stdbool.h>

bool test_main(uart_t console)
{
    (void)console;
    return false;
}
