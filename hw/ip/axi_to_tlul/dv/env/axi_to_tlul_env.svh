// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// An AXI manager agent drives the AXI port of the DUT and a TL-UL agent in device mode answers its
// TL-UL port. The predictor takes the bursts completed on the AXI port, the scoreboard checks them
// and the TL-UL accesses.
class axi_to_tlul_env extends uvm_env;
  `uvm_component_utils(axi_to_tlul_env)

  // Set by the test before build_phase
  axi_to_tlul_env_cfg cfg;

  axi_mgr_agent          m_mgr_agent;
  tl_agent               m_tl_agent;
  axi_to_tlul_predictor  m_predictor;
  axi_to_tlul_scoreboard m_scoreboard;
  axi_to_tlul_env_cov    m_cov;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void connect_phase(uvm_phase phase);
endclass : axi_to_tlul_env


function axi_to_tlul_env::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_to_tlul_env::build_phase(uvm_phase phase);
  if (cfg == null) begin
    `uvm_fatal("build", "cfg is null")
  end

  m_mgr_agent    = axi_mgr_agent::type_id::create("m_mgr_agent", this);
  m_tl_agent     = tl_agent::type_id::create("m_tl_agent", this);
  m_tl_agent.cfg = cfg.m_tl_agent_cfg;

  m_predictor      = axi_to_tlul_predictor::type_id::create("m_predictor", this);
  m_predictor.cfg  = cfg;
  m_scoreboard     = axi_to_tlul_scoreboard::type_id::create("m_scoreboard", this);
  m_scoreboard.cfg = cfg;
  if (cfg.en_cov) begin
    m_cov = axi_to_tlul_env_cov::type_id::create("m_cov", this);
  end
endfunction : build_phase

function void axi_to_tlul_env::connect_phase(uvm_phase phase);
  axi_vif_t mgr_vif = m_mgr_agent.get_vif();

  cfg.m_bus_bytes = mgr_vif.w_if.data_width / 8;

  m_mgr_agent.m_transaction_port.connect(m_predictor.m_axi_imp);
  m_predictor.m_exp_port.connect(m_scoreboard.m_exp_imp);
  m_tl_agent.monitor.a_chan_port.connect(m_scoreboard.m_tl_a_imp);
  m_tl_agent.monitor.d_chan_port.connect(m_scoreboard.m_tl_d_imp);
  if (cfg.en_cov) begin
    m_cov.m_bus_bytes = cfg.m_bus_bytes;
    m_mgr_agent.m_transaction_port.connect(m_cov.analysis_export);
  end
endfunction : connect_phase
