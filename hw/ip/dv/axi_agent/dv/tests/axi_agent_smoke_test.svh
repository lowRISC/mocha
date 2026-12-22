// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The main test with the knobs of axi_agent_smoke_seq_cfg

class axi_agent_smoke_test extends axi_agent_main_test;
  `uvm_component_utils(axi_agent_smoke_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
endclass : axi_agent_smoke_test


function axi_agent_smoke_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_agent_smoke_test::build_phase(uvm_phase phase);
  axi_agent_seq_cfg::type_id::set_type_override(axi_agent_smoke_seq_cfg::get_type());
  super.build_phase(phase);
endfunction : build_phase
