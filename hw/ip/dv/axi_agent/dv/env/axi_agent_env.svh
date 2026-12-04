// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// AXI agent self-test environment: a manager agent and a subordinate agent. tb.sv cross-wires two
// axi_if instances because one interface can drive only one role.

class axi_agent_env extends dv_base_env #(
    .CFG_T               (axi_agent_env_cfg),
    .VIRTUAL_SEQUENCER_T (axi_agent_virtual_sequencer),
    .SCOREBOARD_T        (axi_agent_scoreboard),
    .COV_T               (axi_agent_env_cov)
  );
  `uvm_component_utils(axi_agent_env)

  axi_mgr_agent m_mgr_agent;
  axi_sub_agent m_sub_agent;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void connect_phase(uvm_phase phase);

  // Class specific methods

  // Give an interface the bus of this run. The agents read it from the interface when they build.
  extern local function void set_bus(axi_vif_t vif);
endclass : axi_agent_env


function axi_agent_env::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_agent_env::build_phase(uvm_phase phase);
  axi_vif_t mgr_vif;
  axi_vif_t sub_vif;

  super.build_phase(phase);

  if (!uvm_config_db#(axi_vif_t)::get(this, "", "mgr_vif", mgr_vif)) begin
    `uvm_fatal(get_full_name(), "Failed to get mgr_vif from uvm_config_db")
  end
  if (!uvm_config_db#(axi_vif_t)::get(this, "", "sub_vif", sub_vif)) begin
    `uvm_fatal(get_full_name(), "Failed to get sub_vif from uvm_config_db")
  end

  set_bus(mgr_vif);
  m_mgr_agent = axi_mgr_agent::type_id::create("m_mgr_agent", this);
  m_mgr_agent.set_vif(mgr_vif);
  set_bus(sub_vif);
  m_sub_agent = axi_sub_agent::type_id::create("m_sub_agent", this);
  m_sub_agent.set_vif(sub_vif);
  m_sub_agent.set_cfg(cfg.m_sub_agent_cfg);
endfunction : build_phase

function void axi_agent_env::connect_phase(uvm_phase phase);
  super.connect_phase(phase);

  m_mgr_agent.m_request_port.connect(scoreboard.m_mgr_request_fifo.analysis_export);
  m_mgr_agent.m_transaction_port.connect(scoreboard.m_mgr_txn_fifo.analysis_export);
  m_sub_agent.m_request_port.connect(scoreboard.m_sub_request_fifo.analysis_export);
  m_sub_agent.m_transaction_port.connect(scoreboard.m_sub_txn_fifo.analysis_export);
  m_sub_agent.m_transaction_port.connect(scoreboard.m_predictor.m_sub_txn_imp);
  m_sub_agent.m_accept_port.connect(scoreboard.m_predictor.m_sub_accept_imp);

  if (cfg.is_active) begin
    virtual_sequencer.m_mgr_sequencer = m_mgr_agent.get_sequencer();
  end
endfunction : connect_phase

function void axi_agent_env::set_bus(axi_vif_t vif);
  // DATA_WIDTH must be at least twice USER_DATA_WIDTH, so set USER first
  vif.set_user_width(cfg.m_user_width);
  vif.set_id_width(cfg.m_id_width);
  vif.set_addr_width(cfg.m_addr_width);
  vif.set_data_width(cfg.m_data_width);
  vif.set_drive_x_when_idle(cfg.m_drive_x_when_idle);
endfunction : set_bus
