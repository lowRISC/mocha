// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package mailbox_seq_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import dv_base_reg_pkg::*;
  import mailbox_ral_pkg::*;
  import mailbox_env_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  // What a round of mailbox_main_vseq sends
  typedef enum int unsigned {
    RoundFromMain,  // One message from the main port
    RoundFromExt,   // One message from the external port
    RoundBothWays   // One message each way at the same time
  } mailbox_round_e;

  // One round of mailbox_main_vseq
  typedef struct {
    mailbox_round_e kind;
    // The receivers start once their sender has found the FIFO full or sent its whole message
    bit late_receiver;
  } mailbox_round_t;

  `include "mailbox_seq_cfg.svh"
  `include "mailbox_vseq_list.svh"
endpackage : mailbox_seq_pkg
