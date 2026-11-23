// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// tagctrl_tag_roundtrip: once Serving with the baseline configuration, or with the init_* region
// in a build that starts from reset, write capabilities with their tags set or clear to the
// covered region, as aligned bursts of one or more whole chunks, mixed with random reads of the
// region, then read each burst back in the same order
class tagctrl_tag_roundtrip_test extends tagctrl_base_test;
  `uvm_component_utils(tagctrl_tag_roundtrip_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);

  // Class specific methods
  extern function void configure_env(tagctrl_env_cfg env_cfg);
endclass : tagctrl_tag_roundtrip_test


function tagctrl_tag_roundtrip_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void tagctrl_tag_roundtrip_test::build_phase(uvm_phase phase);
  super.build_phase(phase);
  tagctrl_seq_cfg::type_id::set_type_override(tagctrl_tag_roundtrip_seq_cfg::get_type());
endfunction : build_phase

function void tagctrl_tag_roundtrip_test::configure_env(tagctrl_env_cfg env_cfg);
  env_cfg.min_set_tags_checked = 1;
endfunction : configure_env
