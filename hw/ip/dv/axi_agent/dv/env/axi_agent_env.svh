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

  // Optional predictor from the manager's monitor, filtering failed transactions
  // (cfg.m_reg_predictor)
  uvm_reg_predictor #(uvm_sequence_item) m_reg_predictor;
  axi_agent_reg_ok_filter                m_reg_filter;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void connect_phase(uvm_phase phase);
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
  if (!uvm_config_db#(virtual axi_agent_probe_if)::get(this, "", "probe_vif",
                                                       cfg.m_probe_vif)) begin
    `uvm_fatal(get_full_name(), "Failed to get probe_vif from uvm_config_db")
  end

  // tb.sv configures interfaces before UVM build
  cfg.m_addr_width  = mgr_vif.aw_if.addr_width;
  cfg.m_data_width  = mgr_vif.w_if.data_width;
  cfg.m_id_width    = mgr_vif.aw_if.id_w_width;
  if (mgr_vif.ar_if.id_r_width < cfg.m_id_width) begin
    cfg.m_id_width = mgr_vif.ar_if.id_r_width;
  end
  cfg.m_user_width  = mgr_vif.aw_if.user_req_width;
  if (mgr_vif.ar_if.user_req_width < cfg.m_user_width) begin
    cfg.m_user_width = mgr_vif.ar_if.user_req_width;
  end
  cfg.m_awuser_width = mgr_vif.aw_if.user_req_width;
  cfg.m_aruser_width = mgr_vif.ar_if.user_req_width;
  cfg.m_wuser_width  = mgr_vif.w_if.user_data_width;
  cfg.m_buser_width  = mgr_vif.b_if.user_resp_width;
  cfg.m_ruser_width  = mgr_vif.r_if.user_data_width + mgr_vif.r_if.user_resp_width;
  cfg.m_is_lite      = mgr_vif.is_lite;
  cfg.m_sub_buser_width = sub_vif.b_if.user_resp_width;
  cfg.m_sub_ruser_width = sub_vif.r_if.user_data_width + sub_vif.r_if.user_resp_width;
  cfg.m_sub_is_lite     = sub_vif.is_lite;

  // Fit the traffic window to the address width
  if (mgr_vif.aw_if.addr_width < 32) begin
    bit [AxiMaxAddrWidth-1:0] space = AxiMaxAddrWidth'(1) << mgr_vif.aw_if.addr_width;

    cfg.m_addr_lo = 0;
    cfg.m_addr_hi = ((space < AxiWinBytes) ? space : AxiWinBytes) - 1;
  end

  if (sub_vif.w_if.data_width !== mgr_vif.w_if.data_width ||
      sub_vif.aw_if.id_w_width !== mgr_vif.aw_if.id_w_width ||
      sub_vif.ar_if.id_r_width !== mgr_vif.ar_if.id_r_width ||
      sub_vif.aw_if.addr_width !== mgr_vif.aw_if.addr_width ||
      sub_vif.is_lite !== mgr_vif.is_lite) begin
    `uvm_fatal(get_full_name(), "The two interfaces describe different buses.")
  end

  // Agents copy the interface's idle policy during build
  mgr_vif.set_drive_x_when_idle(cfg.m_drive_x_when_idle);
  m_mgr_agent = axi_mgr_agent::type_id::create("m_mgr_agent", this);
  m_mgr_agent.set_vif(mgr_vif);
  sub_vif.set_drive_x_when_idle(cfg.m_drive_x_when_idle);
  m_sub_agent = axi_sub_agent::type_id::create("m_sub_agent", this);
  m_sub_agent.set_vif(sub_vif);
  m_sub_agent.set_cfg(cfg.m_sub_agent_cfg);

  if (cfg.m_reg_predictor) begin
    m_reg_predictor = uvm_reg_predictor#(uvm_sequence_item)::type_id::create("m_reg_predictor",
                                                                             this);
    m_reg_filter    = axi_agent_reg_ok_filter::type_id::create("m_reg_filter", this);
  end
endfunction : build_phase

function void axi_agent_env::connect_phase(uvm_phase phase);
  super.connect_phase(phase);

  m_mgr_agent.m_request_port.connect(scoreboard.m_mgr_request_fifo.analysis_export);
  m_mgr_agent.m_transaction_port.connect(scoreboard.m_mgr_txn_fifo.analysis_export);
  m_sub_agent.m_request_port.connect(scoreboard.m_sub_request_fifo.analysis_export);
  m_sub_agent.m_transaction_port.connect(scoreboard.m_sub_txn_fifo.analysis_export);
  m_sub_agent.m_accept_port.connect(scoreboard.m_sub_accept_fifo.analysis_export);

  if (cfg.is_active) begin
    virtual_sequencer.m_mgr_agent     = m_mgr_agent;
    virtual_sequencer.m_sub_agent     = m_sub_agent;
    virtual_sequencer.m_mgr_sequencer = m_mgr_agent.get_sequencer();
    virtual_sequencer.m_sub_sequencer = m_sub_agent.get_sequencer();
    virtual_sequencer.m_mgr_driver_txn_port.connect(
        scoreboard.m_mgr_driver_txn_fifo.analysis_export);
  end

  if (m_reg_predictor != null) begin
    m_reg_filter.m_adapter    = m_mgr_agent.get_reg_adapter();
    m_reg_predictor.adapter   = m_mgr_agent.get_reg_adapter();
    m_mgr_agent.m_transaction_port.connect(m_reg_filter.analysis_export);
    m_reg_filter.m_out_port.connect(m_reg_predictor.bus_in);
    virtual_sequencer.m_reg_predictor = m_reg_predictor;
    virtual_sequencer.m_reg_filter    = m_reg_filter;
  end
endfunction : connect_phase
