// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The smoke test on a bus with 1024 bit data

class axi_agent_widest_bus_test extends axi_agent_smoke_test;
  `uvm_component_utils(axi_agent_widest_bus_test)

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);

  // Methods extending base methods from dv_base_test
  extern function void initialize_env_cfg();
endclass : axi_agent_widest_bus_test


function axi_agent_widest_bus_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_agent_widest_bus_test::initialize_env_cfg();
  super.initialize_env_cfg();
  cfg.m_data_width = 1024;
endfunction : initialize_env_cfg
