// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#include "hal/mailbox.h"
#include "hal/mocha.h"
#include "runtime/print.h"
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// Number of times SW polls the read FIFO for one word before it gives up
#define EXT_TX_RX_POLL_COUNT (100000u)

// The symbols below are overwritten through sw_symbol_backdoor_overwrite() in
// top_chip_dv_mailbox_ext_tx_rx_vseq.svh. The AXI manager agent on the external mailbox port sends
// ext_to_cpu_msg and expects cpu_to_ext_msg back.
volatile const uint64_t ext_to_cpu_msg[MAILBOX_FIFO_DEPTH] = {
    0x0123456789abcdefull,
    0x1032547698badcfeull,
    0x2301674589efabcdull,
};
volatile const uint64_t cpu_to_ext_msg[MAILBOX_FIFO_DEPTH] = {
    0xfedcba9876543210ull,
    0xefcdab8967452301ull,
    0xdcfe98ba54761032ull,
};

bool test_main(uart_t console)
{
    mailbox_t mailbox = mocha_system_mailbox();

    // ERROR clears on read, and the reset value of its READ_ERR bit is unclear (#755), so clear it
    // before the exchange. The check after it then only sees errors this test caused.
    (void)mailbox_get_r_error(mailbox);

    for (size_t i = 0u; i < MAILBOX_FIFO_DEPTH; i++) {
        size_t polls = 0u;
        while (mailbox_empty(mailbox)) {
            if (++polls == EXT_TX_RX_POLL_COUNT) {
                uprintf(console, "Timed out waiting for word %x from the external port\n",
                        (unsigned)i);
                return false;
            }
        }
        uint64_t word = mailbox_read(mailbox);
        if (word != ext_to_cpu_msg[i]) {
            uprintf(console, "Word %x from the external port: expected 0x%lx, got 0x%lx\n",
                    (unsigned)i, ext_to_cpu_msg[i], word);
            return false;
        }
    }

    if (mailbox_get_r_error(mailbox)) {
        uprintf(console, "Read error flagged while receiving from the external port\n");
        return false;
    }

    for (size_t i = 0u; i < MAILBOX_FIFO_DEPTH; i++) {
        mailbox_write(mailbox, cpu_to_ext_msg[i]);
    }
    return true;
}
