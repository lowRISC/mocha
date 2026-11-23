// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// tagctrl_region_registers_readback: write covered_base, covered_top and tag_table_base with any
// 64-bit value and read each write back
class tagctrl_region_registers_readback_test extends tagctrl_base_test;
  `uvm_component_utils(tagctrl_region_registers_readback_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
endclass : tagctrl_region_registers_readback_test


function tagctrl_region_registers_readback_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void tagctrl_region_registers_readback_test::build_phase(uvm_phase phase);
  super.build_phase(phase);
  tagctrl_seq_cfg::type_id::set_type_override(
    tagctrl_region_registers_readback_seq_cfg::get_type());
endfunction : build_phase
