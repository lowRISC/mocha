// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// tagctrl_register_map: while unlocked and Unconfigured, read, write and read again each
// register. Control writes carry no command, and the region registers are written with a valid
// configuration.
class tagctrl_register_map_test extends tagctrl_base_test;
  `uvm_component_utils(tagctrl_register_map_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
endclass : tagctrl_register_map_test


function tagctrl_register_map_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void tagctrl_register_map_test::build_phase(uvm_phase phase);
  super.build_phase(phase);
  tagctrl_seq_cfg::type_id::set_type_override(tagctrl_register_map_seq_cfg::get_type());
endfunction : build_phase
