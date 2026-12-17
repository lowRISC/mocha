// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// An AXI manager agent drives each host port of the DUT and an AXI subordinate agent answers each
// device port from its memory. The predictor takes the requests on the host ports, and the
// scoreboard checks the transactions on every port against its expectations.
class axi_xbar_env extends uvm_env;
  `uvm_component_utils(axi_xbar_env)

  // Set by the test before build_phase
  axi_xbar_env_cfg cfg;

  axi_mgr_agent       m_host_agent[NumHosts];
  axi_sub_agent       m_dev_agent[NumDevices];
  axi_xbar_predictor  m_predictor;
  axi_xbar_scoreboard m_scoreboard;
  axi_xbar_env_cov    m_cov;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void connect_phase(uvm_phase phase);
endclass : axi_xbar_env


function axi_xbar_env::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_xbar_env::build_phase(uvm_phase phase);
  if (cfg == null) begin
    `uvm_fatal("build", "cfg is null")
  end

  foreach (m_host_agent[i]) begin
    m_host_agent[i] = axi_mgr_agent::type_id::create({"m_host_agent_", HostName[i]}, this);
  end
  foreach (m_dev_agent[i]) begin
    m_dev_agent[i] = axi_sub_agent::type_id::create({"m_dev_agent_", DeviceName[i]}, this);
    m_dev_agent[i].set_cfg(cfg.m_dev_cfg[i]);
  end

  m_predictor      = axi_xbar_predictor::type_id::create("m_predictor", this);
  m_predictor.cfg  = cfg;
  m_scoreboard     = axi_xbar_scoreboard::type_id::create("m_scoreboard", this);
  m_scoreboard.cfg = cfg;
  if (cfg.en_cov) begin
    m_cov = axi_xbar_env_cov::type_id::create("m_cov", this);
  end
endfunction : build_phase

function void axi_xbar_env::connect_phase(uvm_phase phase);
  axi_vif_t host_vif = m_host_agent[0].get_vif();

  cfg.m_bus_bytes     = host_vif.w_if.data_width / 8;
  cfg.m_host_id_width = host_vif.aw_if.id_w_width;

  foreach (m_host_agent[i]) begin
    m_host_agent[i].m_request_port.connect(m_predictor.m_req_fifo[i].analysis_export);
    m_host_agent[i].m_transaction_port.connect(m_scoreboard.m_host_txn_fifo[i].analysis_export);
  end
  foreach (m_dev_agent[i]) begin
    m_dev_agent[i].m_request_port.connect(m_scoreboard.m_dev_req_imp);
    m_dev_agent[i].m_transaction_port.connect(m_scoreboard.m_dev_txn_fifo[i].analysis_export);
  end
  m_predictor.m_exp_port.connect(m_scoreboard.m_exp_imp);
  if (cfg.en_cov) begin
    m_predictor.m_exp_port.connect(m_cov.analysis_export);
  end
endfunction : connect_phase
