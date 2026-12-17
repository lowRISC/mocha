// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package axi_xbar_env_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import axi_widths_pkg::*;
  import axi_agent_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  // The host and device ports of the crossbar in top_chip_system, named and ordered as the enums
  // axi_hosts_t and axi_devices_t of top_pkg
  parameter int unsigned NumHosts   = top_pkg::AxiXbarHosts;
  parameter int unsigned NumDevices = top_pkg::AxiXbarDevices;
  parameter string HostName [NumHosts] = '{"CVA6", "DM_HOST"};
  parameter string DeviceName [NumDevices] = '{"RomCtrlMem", "SRAM", "DM_DEV", "Mailbox",
                                               "SwDvWindow", "TopPortInterface", "RestOfChip",
                                               "TlCrossbar", "DRAM"};

  // The address map of the crossbar: one rule per device
  parameter int unsigned NumAddrRules = NumDevices;
  typedef axi_pkg::xbar_rule_64_t [NumAddrRules-1:0] addr_map_t;

  typedef bit [AxiMaxIdWidth-1:0]   id_t;
  typedef bit [AxiMaxAddrWidth-1:0] addr_t;

  // An address, or the end of the address space
  typedef bit [AxiMaxAddrWidth:0] addr_end_t;

  `include "axi_xbar_dev_mem.svh"
  `include "axi_xbar_env_cfg.svh"
  `include "axi_xbar_exp_item.svh"
  `include "axi_xbar_predictor.svh"
  `include "axi_xbar_scoreboard.svh"
  `include "axi_xbar_env_cov.svh"
  `include "axi_xbar_env.svh"
endpackage : axi_xbar_env_pkg
