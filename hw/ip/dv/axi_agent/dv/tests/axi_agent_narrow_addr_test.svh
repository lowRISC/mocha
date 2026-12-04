// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The smoke test on a bus with a 12 bit address

class axi_agent_narrow_addr_test extends axi_agent_smoke_test;
  `uvm_component_utils(axi_agent_narrow_addr_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);

  // Methods extending base methods from dv_base_test
  extern function void initialize_env_cfg();
endclass : axi_agent_narrow_addr_test


function axi_agent_narrow_addr_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_agent_narrow_addr_test::initialize_env_cfg();
  super.initialize_env_cfg();
  cfg.m_addr_width = 12;
endfunction : initialize_env_cfg
