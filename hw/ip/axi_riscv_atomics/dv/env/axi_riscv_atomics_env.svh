// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// An AXI manager agent drives the subordinate port of the DUT and an AXI subordinate agent answers
// its manager port from its memory. The predictor takes the accesses on the subordinate port, the
// scoreboard checks them and the transactions on the manager port.
class axi_riscv_atomics_env extends uvm_env;
  `uvm_component_utils(axi_riscv_atomics_env)

  // Set by the test before build_phase
  axi_riscv_atomics_env_cfg cfg;

  axi_mgr_agent                m_mgr_agent;
  axi_sub_agent                m_sub_agent;
  axi_riscv_atomics_predictor  m_predictor;
  axi_riscv_atomics_scoreboard m_scoreboard;
  axi_riscv_atomics_env_cov    m_cov;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void connect_phase(uvm_phase phase);
endclass : axi_riscv_atomics_env


function axi_riscv_atomics_env::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_riscv_atomics_env::build_phase(uvm_phase phase);
  if (cfg == null) begin
    `uvm_fatal("build", "cfg is null")
  end

  m_mgr_agent = axi_mgr_agent::type_id::create("m_mgr_agent", this);
  m_sub_agent = axi_sub_agent::type_id::create("m_sub_agent", this);
  m_sub_agent.set_cfg(cfg.m_sub_cfg);

  m_predictor      = axi_riscv_atomics_predictor::type_id::create("m_predictor", this);
  m_predictor.cfg  = cfg;
  m_scoreboard     = axi_riscv_atomics_scoreboard::type_id::create("m_scoreboard", this);
  m_scoreboard.cfg = cfg;
  if (cfg.en_cov) begin
    m_cov = axi_riscv_atomics_env_cov::type_id::create("m_cov", this);
  end
endfunction : build_phase

function void axi_riscv_atomics_env::connect_phase(uvm_phase phase);
  axi_vif_t mgr_vif = m_mgr_agent.get_vif();

  cfg.m_bus_bytes = mgr_vif.w_if.data_width / 8;

  m_mgr_agent.m_transaction_port.connect(m_predictor.m_up_txn_imp);
  m_mgr_agent.m_transaction_port.connect(m_scoreboard.m_up_txn_fifo.analysis_export);
  m_predictor.m_exp_port.connect(m_scoreboard.m_exp_fifo.analysis_export);
  m_sub_agent.m_request_port.connect(m_scoreboard.m_dn_req_imp);
  m_sub_agent.m_transaction_port.connect(m_scoreboard.m_dn_txn_imp);
  if (cfg.en_cov) begin
    m_mgr_agent.m_transaction_port.connect(m_cov.analysis_export);
  end
endfunction : connect_phase
