// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs of mailbox_smoke: a few rounds of messages of two words or more, some of them both ways and
// some with late receivers that let the sender fill the FIFO
class mailbox_smoke_seq_cfg extends mailbox_seq_cfg;
  `uvm_object_utils(mailbox_smoke_seq_cfg)

  // With at least four rounds and these shares, every run has both-ways and single rounds, a late
  // receiver in each kind, so that both FIFOs fill before their first read, and on-time receivers
  constraint mix_c {
    num_rounds inside {[4:8]};
    both_ways_pct inside {[25:75]};
    late_receiver_pct inside {[50:60]};
  }

  // Every message checks the order of its words, and the messages of late receivers are longer than
  // the FIFO
  constraint smoke_words_c {
    min_words >= 2;
    max_words inside {[MailboxDepth + 1:2 * MailboxDepth]};
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
endclass : mailbox_smoke_seq_cfg


function mailbox_smoke_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new
