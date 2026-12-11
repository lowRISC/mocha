// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class axi_riscv_atomics_env_cfg extends uvm_object;
  `uvm_object_utils(axi_riscv_atomics_env_cfg)

  virtual clk_rst_if clk_rst_vif;

  // Settings and memory of the subordinate agent on the manager port of the DUT
  axi_sub_agent_cfg m_sub_cfg;

  // Width of the data buses in bytes, which the environment reads from the bus
  int unsigned m_bus_bytes;

  // Exact number of accesses on the subordinate port of the DUT that the scoreboard must check, and
  // how many of each kind, which the test sets to prevent a pass without checks
  int unsigned m_num_accesses;
  int unsigned m_num_of_kind[axi_riscv_atomics_access_e];

  // Build the coverage model when +en_cov=1 is set
  bit en_cov;

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Class specific methods
  // Create the configuration of the subordinate agent, whose memory reads as a nonzero byte where
  // nothing was written
  extern function void initialize();
endclass : axi_riscv_atomics_env_cfg


function axi_riscv_atomics_env_cfg::new(string name = "");
  super.new(name);
endfunction : new

function void axi_riscv_atomics_env_cfg::initialize();
  m_sub_cfg = axi_sub_agent_cfg::type_id::create("m_sub_cfg");
  m_sub_cfg.m_default_byte = $urandom_range(8'hff, 8'h01);
endfunction : initialize
