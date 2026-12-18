// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class uart16550_env_cfg extends uvm_object;
  virtual clk_rst_if clk_rst_vif;
  // Build the functional coverage model, set by +en_cov=1
  bit en_cov;

  uart16550_main_reg_block main_ral;
  uart16550_dl_reg_block dl_ral;
  uart16550_wo_reg_block wo_ral;

  // Negative counts leave the stream length unconstrained for passive use.
  int expected_tx = -1;
  int expected_rx = -1;
  bit require_rx_before_read;
  bit require_tx_busy_sample;
  bit check_final_lsr;

  tl_agent_cfg        m_tl_agent_cfg;
  uart_agent_cfg      m_uart_agent_cfg;
  alert_esc_agent_cfg m_alert_agent_cfg;

  `uvm_object_utils(uart16550_env_cfg)

  function new(string name = "");
    super.new(name);

    m_tl_agent_cfg = tl_agent_cfg::type_id::create("m_tl_agent_cfg");
    m_tl_agent_cfg.if_mode = Host;
    m_tl_agent_cfg.en_cov  = 0;

    m_uart_agent_cfg = uart_agent_cfg::type_id::create("m_uart_agent_cfg");
    m_uart_agent_cfg.if_mode = Device;  // drives cio_rx_i, monitors cio_tx_o
    m_uart_agent_cfg.en_cov  = 0;

    // The alert receiver uses the DUT clock, initializes after reset and acknowledges alerts.
    // is_async selects the agent clock, not the DUT AlertAsyncOn synchronizers.
    // Asynchronous clock/skew testing is later work. Delay automatic pings beyond the 1 ms
    // whole-test limit.
    m_alert_agent_cfg = alert_esc_agent_cfg::type_id::create("m_alert_agent_cfg");
    m_alert_agent_cfg.is_alert       = 1;
    m_alert_agent_cfg.if_mode        = Device;
    m_alert_agent_cfg.is_async       = 0;
    m_alert_agent_cfg.en_cov         = 0;
    m_alert_agent_cfg.ping_delay_min = 1_000_000;
    m_alert_agent_cfg.ping_delay_max = 1_000_000;
  endfunction

  function void set_passive();
    m_tl_agent_cfg.is_active = 0;
    m_uart_agent_cfg.is_active = 0;
    m_alert_agent_cfg.is_active = 0;
  endfunction

  function void initialize();
    main_ral = uart16550_main_reg_block::type_id::create("main_ral");
    dl_ral = uart16550_dl_reg_block::type_id::create("dl_ral");
    wo_ral = uart16550_wo_reg_block::type_id::create("wo_ral");
    main_ral.build(0);
    dl_ral.build(0);
    wo_ral.build(0);
    main_ral.lock_model();
    dl_ral.lock_model();
    wo_ral.lock_model();
  endfunction
endclass
