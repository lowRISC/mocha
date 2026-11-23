// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// tagctrl_static_configuration: in a build that starts from reset, with the configuration
// subordinate idle, write capabilities to the init_* region straight after reset, while the
// controller is still zeroing, mixed with random reads of the region, then read each burst back
// in the same order
class tagctrl_static_configuration_test extends tagctrl_base_test;
  `uvm_component_utils(tagctrl_static_configuration_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);

  // Class specific methods
  extern function void configure_env(tagctrl_env_cfg env_cfg);
endclass : tagctrl_static_configuration_test


function tagctrl_static_configuration_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void tagctrl_static_configuration_test::build_phase(uvm_phase phase);
  super.build_phase(phase);
  tagctrl_seq_cfg::type_id::set_type_override(tagctrl_static_configuration_seq_cfg::get_type());
endfunction : build_phase

function void tagctrl_static_configuration_test::configure_env(tagctrl_env_cfg env_cfg);
  env_cfg.min_set_tags_checked = 1;
endfunction : configure_env
