// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Base of the step sequences, which make the accesses of one function of the Mocha mailbox driver
// (sw/device/lib/hal/mailbox.h), and of the sequences that chain them. Each sequence accesses one
// port through the register block of that port only, so it runs on whichever bus the block is
// mapped to and is started with start(null). None checks anything: the scoreboard does.
//
// A step does not pass itself as the parent of its register access. The register map then makes a
// parent for the access and removes it from the bus sequencer afterwards, which it does not do for
// a parent given by the caller.
class mailbox_base_seq extends uvm_sequence;
  `uvm_object_utils(mailbox_base_seq)

  // Register block of the port, set before start()
  mailbox_reg_block m_ral;

  // Clock that the waits between accesses count, set before start()
  virtual clk_rst_if m_clk_rst_vif;

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Class specific methods
  // Start seq as a child of this sequence, with the register block and the clock of this one
  extern protected task start_child(mailbox_base_seq seq);

  // Wait a few clock cycles between two reads of STATUS
  extern protected task poll_gap();
endclass : mailbox_base_seq


function mailbox_base_seq::new(string name = "");
  super.new(name);
endfunction : new

task mailbox_base_seq::start_child(mailbox_base_seq seq);
  seq.m_ral         = m_ral;
  seq.m_clk_rst_vif = m_clk_rst_vif;
  seq.start(null, this);
endtask : start_child

task mailbox_base_seq::poll_gap();
  m_clk_rst_vif.wait_clks($urandom_range(1, 4));
endtask : poll_gap
