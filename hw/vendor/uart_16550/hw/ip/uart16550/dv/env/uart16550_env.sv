// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class uart16550_env extends uvm_env;
  uart16550_env_cfg cfg;

  tl_agent        m_tl_agent;
  uart_agent      m_uart_agent;
  alert_esc_agent m_alert_agent;

  uart16550_predictor predictor;
  uart16550_scoreboard scoreboard;
  uart16550_virtual_sequencer vseqr;
  uvm_tlm_analysis_fifo #(alert_esc_seq_item) alert_fifo;

  `uvm_component_utils(uart16550_env)

  // Functional coverage model, built when cfg.en_cov is set
  uart16550_env_cov cov;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(uart16550_env_cfg)::get(this, "", "cfg", cfg)) begin
      `uvm_fatal(`gfn, "failed to get cfg from uvm_config_db")
    end
    if (!uvm_config_db#(virtual clk_rst_if)::get(this, "", "clk_rst_vif", cfg.clk_rst_vif)) begin
      `uvm_fatal(`gfn, "failed to get clk_rst_vif from uvm_config_db")
    end

    m_tl_agent = tl_agent::type_id::create("m_tl_agent", this);
    uvm_config_db#(tl_agent_cfg)::set(this, "m_tl_agent*", "cfg", cfg.m_tl_agent_cfg);
    m_uart_agent = uart_agent::type_id::create("m_uart_agent", this);
    uvm_config_db#(uart_agent_cfg)::set(this, "m_uart_agent*", "cfg", cfg.m_uart_agent_cfg);
    m_alert_agent = alert_esc_agent::type_id::create("m_alert_agent", this);
    uvm_config_db#(alert_esc_agent_cfg)::set(this, "m_alert_agent*", "cfg", cfg.m_alert_agent_cfg);

    predictor = uart16550_predictor::type_id::create("predictor", this);
    scoreboard = uart16550_scoreboard::type_id::create("scoreboard", this);
    scoreboard.cfg = cfg;
    alert_fifo = new("alert_fifo", this);
    if (cfg.m_tl_agent_cfg.is_active) begin
      vseqr = uart16550_virtual_sequencer::type_id::create("vseqr", this);
      vseqr.cfg = cfg;
    end
    if (cfg.en_cov) begin
      cov = uart16550_env_cov::type_id::create("cov", this);
    end
  endfunction

  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    // The TL monitor attaches the original A request to each accepted D response.
    m_tl_agent.monitor.d_chan_port.connect(predictor.analysis_export);
    predictor.predictions.connect(scoreboard.tl_imp);
    m_uart_agent.monitor.tx_analysis_port.connect(scoreboard.tx_imp);
    m_uart_agent.monitor.rx_analysis_port.connect(scoreboard.rx_imp);
    m_alert_agent.monitor.alert_esc_port.connect(alert_fifo.analysis_export);
    cfg.m_uart_agent_cfg.set_baud_rate(BaudRate1Mbps);
    if (vseqr != null) begin
      vseqr.bus.tl_sequencer_h = m_tl_agent.sequencer;
      vseqr.bus.clk_rst_vif = cfg.clk_rst_vif;
      vseqr.uart_sqr = m_uart_agent.sequencer;
      vseqr.setup_model(cfg.main_ral);
      vseqr.setup_model(cfg.dl_ral);
      vseqr.setup_model(cfg.wo_ral);
      m_uart_agent.monitor.tx_analysis_port.connect(vseqr.tx_fifo.analysis_export);
    end
    if (cov != null) begin
      m_tl_agent.monitor.d_chan_port.connect(cov.analysis_export);
      m_uart_agent.monitor.tx_analysis_port.connect(cov.tx_imp);
      m_uart_agent.monitor.rx_analysis_port.connect(cov.rx_imp);
    end
  endfunction

  task run_phase(uvm_phase phase);
    fork
      check_alert_items();
      monitor_resets();
    join_none
  endtask

  // A normal ping response is expected when observing a system alert handler.
  virtual task check_alert_items();
    alert_esc_seq_item item;
    forever begin
      alert_fifo.get(item);
      if (item.alert_esc_type == AlertEscPingTrans && !item.ping_timeout &&
          item.alert_handshake_sta == AlertAckReceived) continue;
      `uvm_error(`gfn, $sformatf("Unexpected alert monitor item: %s", item.alert_esc_type.name()))
    end
  endtask

  // Re-arm the initialization check for each reset, including CSR reset tests.
  virtual task monitor_resets();
    forever begin
      wait (!cfg.m_alert_agent_cfg.vif.rst_n);
      predictor.reset();
      scoreboard.reset();
      if (cov != null) begin
        cov.reset();
      end
      cfg.m_uart_agent_cfg.reset_asserted();
      if (vseqr != null) vseqr.tx_fifo.flush();
      wait (cfg.m_alert_agent_cfg.vif.rst_n);
      // The agent's reset_deasserted() drives RX even in passive mode.
      cfg.m_uart_agent_cfg.in_reset = 0;
      @(negedge cfg.m_alert_agent_cfg.vif.clk);
      if (cfg.m_alert_agent_cfg.vif.rst_n && cfg.m_uart_agent_cfg.vif.uart_tx !== 1'b1)
        `uvm_error(`gfn, "SOUT must be idle high after reset")

      // The monitor checks alert_tx. Guard receiver stimulus separately after initialization.
      while (cfg.m_alert_agent_cfg.vif.rst_n) begin
        if (cfg.m_alert_agent_cfg.alert_init_done) begin
          if ((cfg.m_alert_agent_cfg.vif.alert_rx.ack_p ^
               cfg.m_alert_agent_cfg.vif.alert_rx.ack_n) !== 1'b1 ||
              (cfg.m_alert_agent_cfg.vif.alert_rx.ping_p ^
               cfg.m_alert_agent_cfg.vif.alert_rx.ping_n) !== 1'b1)
            `uvm_error(`gfn, "Invalid alert receiver encoding after initialization")
        end
        @(negedge cfg.m_alert_agent_cfg.vif.clk);
      end
    end
  endtask

  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if (!cfg.m_alert_agent_cfg.alert_init_done)
      `uvm_error(`gfn, "Alert channel initialization never completed")
    if (alert_fifo.used()) `uvm_error(`gfn, "Unchecked alert item at end of test")
  endfunction
endclass
