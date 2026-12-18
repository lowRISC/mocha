// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The JTAG agent drives the TAP as a debugger, the DMI and SBA monitors infer the DMI and system
// bus accesses from its scans, an AXI subordinate agent answers the host port as the system bus,
// an AXI manager agent drives the device port as the hart and the pins monitor samples the control
// and status pins. The predictor takes everything from the monitors and the scoreboard checks its
// expectations.
class riscv_debug_module_env extends uvm_env;
  `uvm_component_utils(riscv_debug_module_env)

  // Set by the test before build_phase
  riscv_debug_module_env_cfg cfg;

  jtag_agent                        m_jtag_agent;
  jtag_dmi_monitor #()              m_dmi_monitor;
  sba_access_monitor #()            m_sba_monitor;
  axi_sub_agent                     m_sys_agent;
  axi_mgr_agent                     m_hart_agent;
  riscv_debug_module_pins_monitor   m_pins_monitor;
  riscv_debug_module_predictor      m_predictor;
  riscv_debug_module_scoreboard     m_scoreboard;
  riscv_debug_module_env_cov        m_cov;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void connect_phase(uvm_phase phase);
endclass : riscv_debug_module_env


function riscv_debug_module_env::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void riscv_debug_module_env::build_phase(uvm_phase phase);
  axi_vif_t sys_vif;

  if (cfg == null) begin
    `uvm_fatal("build", "cfg is null")
  end
  // The monitors read the system bus widths from the register model in their build_phase
  if (!uvm_config_db#(axi_vif_t)::get(this, "m_sys_agent", "vif", sys_vif)) begin
    `uvm_fatal("build", "failed to get the vif of m_sys_agent from uvm_config_db")
  end
  cfg.set_bus_widths(sys_vif.aw_if.addr_width, sys_vif.w_if.data_width / 8);

  m_jtag_agent = jtag_agent::type_id::create("m_jtag_agent", this);
  uvm_config_db#(jtag_agent_cfg)::set(this, "m_jtag_agent*", "cfg", cfg.m_jtag_agent_cfg);

  m_dmi_monitor     = jtag_dmi_monitor#()::type_id::create("m_dmi_monitor", this);
  m_dmi_monitor.cfg = cfg.m_jtag_agent_cfg;
  m_dmi_monitor.set_dmi_address(cfg.m_jtag_agent_cfg.jtag_dtm_ral.dmi.get_address());

  m_sba_monitor              = sba_access_monitor#()::type_id::create("m_sba_monitor", this);
  m_sba_monitor.cfg          = cfg.m_jtag_agent_cfg;
  m_sba_monitor.jtag_dmi_ral = cfg.jtag_dmi_ral;

  m_sys_agent = axi_sub_agent::type_id::create("m_sys_agent", this);
  m_sys_agent.set_cfg(cfg.m_sys_cfg);
  m_hart_agent = axi_mgr_agent::type_id::create("m_hart_agent", this);

  m_pins_monitor     = riscv_debug_module_pins_monitor::type_id::create("m_pins_monitor", this);
  m_pins_monitor.cfg = cfg;
  m_predictor        = riscv_debug_module_predictor::type_id::create("m_predictor", this);
  m_predictor.cfg    = cfg;
  m_scoreboard       = riscv_debug_module_scoreboard::type_id::create("m_scoreboard", this);
  m_scoreboard.cfg   = cfg;
  if (cfg.en_cov) begin
    m_cov = riscv_debug_module_env_cov::type_id::create("m_cov", this);
  end
endfunction : build_phase

function void riscv_debug_module_env::connect_phase(uvm_phase phase);
  m_jtag_agent.monitor.analysis_port.connect(m_dmi_monitor.jtag_item_fifo.analysis_export);
  m_dmi_monitor.analysis_port.connect(m_sba_monitor.jtag_dmi_fifo.analysis_export);
  m_jtag_agent.monitor.analysis_port.connect(m_predictor.m_jtag_imp);
  m_dmi_monitor.analysis_port.connect(m_predictor.m_dmi_imp);
  m_dmi_monitor.req_analysis_port.connect(m_predictor.m_dmi_req_imp);
  m_sba_monitor.analysis_port.connect(m_predictor.m_sba_imp);
  m_hart_agent.m_request_port.connect(m_predictor.m_hart_req_imp);
  m_hart_agent.m_request_port.connect(m_scoreboard.m_hart_req_imp);
  m_hart_agent.m_transaction_port.connect(m_predictor.m_hart_txn_imp);
  m_sys_agent.m_request_port.connect(m_scoreboard.m_sys_req_imp);
  m_sys_agent.m_transaction_port.connect(m_scoreboard.m_sys_txn_imp);
  m_pins_monitor.analysis_port.connect(m_predictor.m_pins_imp);
  m_pins_monitor.analysis_port.connect(m_scoreboard.m_pins_imp);
  m_predictor.m_exp_port.connect(m_scoreboard.m_exp_imp);
  if (cfg.en_cov) begin
    m_predictor.m_exp_port.connect(m_cov.analysis_export);
  end
endfunction : connect_phase
