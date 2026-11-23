// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// tagctrl_control_start: while unlocked and Unconfigured, program the baseline configuration and
// start. Status must leave Unconfigured for Zeroing, then reach Serving.
class tagctrl_control_start_test extends tagctrl_base_test;
  `uvm_component_utils(tagctrl_control_start_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);

  // Class specific methods
  extern function void configure_env(tagctrl_env_cfg env_cfg);
endclass : tagctrl_control_start_test


function tagctrl_control_start_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void tagctrl_control_start_test::build_phase(uvm_phase phase);
  super.build_phase(phase);
  tagctrl_seq_cfg::type_id::set_type_override(tagctrl_control_start_seq_cfg::get_type());
endfunction : build_phase

function void tagctrl_control_start_test::configure_env(tagctrl_env_cfg env_cfg);
  env_cfg.check_zeroing_seen = 1'b1;
endfunction : configure_env
