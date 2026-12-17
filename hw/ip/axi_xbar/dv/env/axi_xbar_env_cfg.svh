// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class axi_xbar_env_cfg extends uvm_object;
  `uvm_object_utils(axi_xbar_env_cfg)

  virtual clk_rst_if clk_rst_vif;

  // The address map that the testbench gives the DUT
  addr_map_t m_addr_map;

  // Settings and memory of the subordinate agent on each device port
  axi_sub_agent_cfg m_dev_cfg[NumDevices];

  // Width of the data buses in bytes and of the host port IDs in bits, which the environment reads
  // from the buses
  int unsigned m_bus_bytes;
  int unsigned m_host_id_width;

  // Exact number of transactions on the host ports that the scoreboard must check, which the test
  // sets to prevent a pass without checks
  int unsigned m_num_txns;

  // Build the coverage model when +en_cov=1 is set
  bit en_cov;

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Class specific methods
  // Create the configuration of each subordinate agent, with a memory whose bytes differ from
  // address to address, read data zeroed outside the lanes of each beat, random READY delays and
  // responses in any order across IDs
  extern function void initialize();
endclass : axi_xbar_env_cfg


function axi_xbar_env_cfg::new(string name = "");
  super.new(name);
endfunction : new

function void axi_xbar_env_cfg::initialize();
  foreach (m_dev_cfg[i]) begin
    axi_sub_agent_cfg dev_cfg = axi_sub_agent_cfg::type_id::create({"m_dev_cfg_", DeviceName[i]});
    axi_xbar_dev_mem  mem     = axi_xbar_dev_mem::type_id::create({"m_dev_mem_", DeviceName[i]});

    mem.m_seed                    = $urandom_range(255);
    dev_cfg.m_mem                 = mem;
    dev_cfg.m_out_of_order        = 1'b1;
    dev_cfg.m_read_interleave     = $urandom_range(1);
    dev_cfg.m_max_read_beat_gap   = $urandom_range(3);
    dev_cfg.m_aw_ready = '{$urandom_range(100), 0, $urandom_range(4)};
    dev_cfg.m_w_ready  = '{$urandom_range(100), 0, $urandom_range(4)};
    dev_cfg.m_ar_ready = '{$urandom_range(100), 0, $urandom_range(4)};
    m_dev_cfg[i] = dev_cfg;
  end
endfunction : initialize
