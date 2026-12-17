// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// axi_xbar_main with the knobs of axi_xbar_smoke_seq_cfg
class axi_xbar_smoke_test extends axi_xbar_main_test;
  `uvm_component_utils(axi_xbar_smoke_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
endclass : axi_xbar_smoke_test


function axi_xbar_smoke_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_xbar_smoke_test::build_phase(uvm_phase phase);
  uvm_object_wrapper smoke_seq_cfg = axi_xbar_smoke_seq_cfg::get_type();

  axi_xbar_seq_cfg::type_id::set_type_override(smoke_seq_cfg);
  super.build_phase(phase);
endfunction : build_phase
