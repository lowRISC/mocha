// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Virtual sequencer for the AXI agent self-test

class axi_agent_virtual_sequencer extends dv_base_virtual_sequencer #(
    .CFG_T(axi_agent_env_cfg),
    .COV_T(axi_agent_env_cov)
  );
  `uvm_component_utils(axi_agent_virtual_sequencer)

  // The manager agent, also providing channel access
  axi_mgr_agent m_mgr_agent;

  // The manager agent's transfer sequencer
  axi_txn_sequencer_t m_mgr_sequencer;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
endclass : axi_agent_virtual_sequencer


function axi_agent_virtual_sequencer::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new
