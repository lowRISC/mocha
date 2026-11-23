// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// tagctrl_reset_state: out of reset, read every register, the performance registers and the
// reserved space
class tagctrl_reset_state_test extends tagctrl_base_test;
  `uvm_component_utils(tagctrl_reset_state_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
endclass : tagctrl_reset_state_test


function tagctrl_reset_state_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void tagctrl_reset_state_test::build_phase(uvm_phase phase);
  super.build_phase(phase);
  tagctrl_seq_cfg::type_id::set_type_override(tagctrl_reset_state_seq_cfg::get_type());
endfunction : build_phase
