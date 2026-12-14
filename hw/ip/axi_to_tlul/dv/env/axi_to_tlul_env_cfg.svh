// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class axi_to_tlul_env_cfg extends uvm_object;
  `uvm_object_utils(axi_to_tlul_env_cfg)

  virtual clk_rst_if clk_rst_vif;
  instr_type_vif_t   instr_type_vif;

  // Settings of the TL-UL agent, a device on the TL-UL port of the DUT
  tl_agent_cfg m_tl_agent_cfg;

  // Width of the AXI data bus in bytes, which the environment reads from the bus
  int unsigned m_bus_bytes;

  // Exact number of bursts on the AXI port that the scoreboard must check, which the test sets to
  // prevent a pass without checks
  int unsigned m_num_bursts;

  // Build the coverage model when +en_cov=1 is set
  bit en_cov;

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Class specific methods
  // Create the configuration of the TL-UL agent
  extern function void initialize();
endclass : axi_to_tlul_env_cfg


function axi_to_tlul_env_cfg::new(string name = "");
  super.new(name);
endfunction : new

function void axi_to_tlul_env_cfg::initialize();
  m_tl_agent_cfg = tl_agent_cfg::type_id::create("m_tl_agent_cfg");
  m_tl_agent_cfg.if_mode = dv_utils_pkg::Device;
  // The coverage model of the environment samples the AXI bursts instead
  m_tl_agent_cfg.en_cov = 1'b0;
endfunction : initialize
