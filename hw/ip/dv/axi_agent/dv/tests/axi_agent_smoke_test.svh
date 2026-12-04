// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The main test with the knobs of axi_agent_smoke_seq_cfg, on a bus of 64-bit data, 5-bit IDs,
// 32-bit addresses and 2-bit USER signals. It fixes every width, so a derived test that runs the
// smoke traffic on another bus only gives the widths new values.

class axi_agent_smoke_test extends axi_agent_main_test;
  `uvm_component_utils(axi_agent_smoke_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);

  // Methods extending base methods from dv_base_test
  extern function void initialize_env_cfg();
endclass : axi_agent_smoke_test


function axi_agent_smoke_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_agent_smoke_test::build_phase(uvm_phase phase);
  axi_agent_seq_cfg::type_id::set_type_override(axi_agent_smoke_seq_cfg::get_type());
  super.build_phase(phase);
endfunction : build_phase

function void axi_agent_smoke_test::initialize_env_cfg();
  super.initialize_env_cfg();
  cfg.m_data_width.rand_mode(0);
  cfg.m_id_width.rand_mode(0);
  cfg.m_addr_width.rand_mode(0);
  cfg.m_user_width.rand_mode(0);
  cfg.m_data_width = 64;
  cfg.m_id_width   = 5;
  cfg.m_addr_width = 32;
  cfg.m_user_width = 2;
endfunction : initialize_env_cfg
