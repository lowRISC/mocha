// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// One message from one port to the other. mailbox_main_vseq randomizes it from the knobs of the
// run, so only the constraints that make a message legal are here.
class mailbox_seq_item extends uvm_sequence_item;
  `uvm_object_utils(mailbox_seq_item)

  // Port that writes the message to MBOXW. The other port reads it from MBOXR.
  rand mailbox_port_e m_sender;

  // The words of the message, in order
  rand uvm_reg_data_t m_words[];

  // The receiver starts only once the sender has found the FIFO full or sent the whole message
  rand bit m_late_receiver;

  constraint m_words_c {
    m_words.size() > 0;
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : mailbox_seq_item


function mailbox_seq_item::new(string name = "");
  super.new(name);
endfunction : new

function string mailbox_seq_item::convert2string();
  return $sformatf("%0d words from port %0s%0s", m_words.size(), PortName[m_sender],
                   m_late_receiver ? ", late receiver" : "");
endfunction : convert2string
