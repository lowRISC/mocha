// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// mailbox_main with the knobs of mailbox_smoke_seq_cfg
class mailbox_smoke_test extends mailbox_main_test;
  `uvm_component_utils(mailbox_smoke_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
endclass : mailbox_smoke_test


function mailbox_smoke_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void mailbox_smoke_test::build_phase(uvm_phase phase);
  mailbox_seq_cfg::type_id::set_type_override(mailbox_smoke_seq_cfg::get_type());
  super.build_phase(phase);
endfunction : build_phase
