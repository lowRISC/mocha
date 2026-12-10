// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Read STATUS once, as mailbox_empty() and mailbox_full() each do, and return both flags
class mailbox_status_seq extends mailbox_base_seq;
  `uvm_object_utils(mailbox_status_seq)

  // STATUS.EMPTY: the read FIFO of the port holds no word
  bit m_empty;

  // STATUS.FULL: the write FIFO of the port has no room
  bit m_full;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : mailbox_status_seq


function mailbox_status_seq::new(string name = "");
  super.new(name);
endfunction : new

task mailbox_status_seq::body();
  uvm_status_e   status;
  uvm_reg_data_t data;

  m_ral.status.read(status, data);
  m_empty = get_field_val(m_ral.status.empty, data);
  m_full  = get_field_val(m_ral.status.full, data);
endtask : body
