// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Send one message through the port of m_ral, as software does with the Mocha mailbox driver:
// before each word, read STATUS until FULL is clear (mailbox_full()), then write the word to MBOXW
// (mailbox_write()). Each access is a step sequence.
class mailbox_sender_seq extends mailbox_base_seq;
  `uvm_object_utils(mailbox_sender_seq)

  // The message, set before start()
  mailbox_seq_item m_item;

  // Set once a read of STATUS has shown FULL
  bit m_found_full;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods
  // Read STATUS until FULL is clear
  extern local task wait_for_room();
endclass : mailbox_sender_seq


function mailbox_sender_seq::new(string name = "");
  super.new(name);
endfunction : new

task mailbox_sender_seq::body();
  foreach (m_item.m_words[i]) begin
    mailbox_write_seq write;

    wait_for_room();
    write = mailbox_write_seq::type_id::create("write");
    write.m_data = m_item.m_words[i];
    start_child(write);
  end
endtask : body

task mailbox_sender_seq::wait_for_room();
  forever begin
    mailbox_status_seq status;

    status = mailbox_status_seq::type_id::create("status");
    start_child(status);
    if (!status.m_full) begin
      break;
    end
    m_found_full = 1'b1;
    poll_gap();
  end
endtask : wait_for_room
