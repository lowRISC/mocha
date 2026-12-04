// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The smoke test on a bus with 32 bit data and 2 bit IDs

class axi_agent_narrow_id_test extends axi_agent_smoke_test;
  `uvm_component_utils(axi_agent_narrow_id_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);

  // Methods extending base methods from dv_base_test
  extern function void initialize_env_cfg();
endclass : axi_agent_narrow_id_test


function axi_agent_narrow_id_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_agent_narrow_id_test::initialize_env_cfg();
  super.initialize_env_cfg();
  cfg.m_data_width = 32;
  cfg.m_id_width   = 2;
endfunction : initialize_env_cfg
