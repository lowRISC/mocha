// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Receive one message on the port of m_ral, as software does with the Mocha mailbox driver: before
// each word, read STATUS until EMPTY is clear (mailbox_empty()), then read the word from MBOXR
// (mailbox_read()). Each access is a step sequence.
class mailbox_receiver_seq extends mailbox_base_seq;
  `uvm_object_utils(mailbox_receiver_seq)

  // The message, set before start(). The sequence reads as many words as it holds.
  mailbox_seq_item m_item;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods
  // Read STATUS until EMPTY is clear
  extern local task wait_for_word();
endclass : mailbox_receiver_seq


function mailbox_receiver_seq::new(string name = "");
  super.new(name);
endfunction : new

task mailbox_receiver_seq::body();
  repeat (m_item.m_words.size()) begin
    mailbox_read_seq read;

    wait_for_word();
    read = mailbox_read_seq::type_id::create("read");
    start_child(read);
  end
endtask : body

task mailbox_receiver_seq::wait_for_word();
  forever begin
    mailbox_status_seq status;

    status = mailbox_status_seq::type_id::create("status");
    start_child(status);
    if (!status.m_empty) begin
      break;
    end
    poll_gap();
  end
endtask : wait_for_word
