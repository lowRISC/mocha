// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Read one word from MBOXR, as mailbox_read() does
class mailbox_read_seq extends mailbox_base_seq;
  `uvm_object_utils(mailbox_read_seq)

  // The word read
  uvm_reg_data_t m_data;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : mailbox_read_seq


function mailbox_read_seq::new(string name = "");
  super.new(name);
endfunction : new

task mailbox_read_seq::body();
  uvm_status_e status;

  m_ral.mboxr.read(status, m_data);
endtask : body
