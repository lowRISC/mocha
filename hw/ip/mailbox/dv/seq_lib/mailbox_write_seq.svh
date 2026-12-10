// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Write one word to MBOXW, as mailbox_write() does
class mailbox_write_seq extends mailbox_base_seq;
  `uvm_object_utils(mailbox_write_seq)

  // The word to write
  rand uvm_reg_data_t m_data;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : mailbox_write_seq


function mailbox_write_seq::new(string name = "");
  super.new(name);
endfunction : new

task mailbox_write_seq::body();
  uvm_status_e status;

  m_ral.mboxw.write(status, m_data);
endtask : body
