// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Run mailbox_csr_bit_bash_vseq
class mailbox_csr_bit_bash_test extends mailbox_base_test;
  `uvm_component_utils(mailbox_csr_bit_bash_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern task run_phase(uvm_phase phase);
endclass : mailbox_csr_bit_bash_test


function mailbox_csr_bit_bash_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

task mailbox_csr_bit_bash_test::run_phase(uvm_phase phase);
  mailbox_csr_bit_bash_vseq vseq = mailbox_csr_bit_bash_vseq::type_id::create("vseq");

  init_vseq(vseq);
  `DV_CHECK_RANDOMIZE_FATAL(vseq)
  phase.raise_objection(this);
  vseq.start(null);
  phase.drop_objection(this);
endtask : run_phase
