// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class top_chip_dv_env extends uvm_env;
  `uvm_component_utils(top_chip_dv_env)

  // Consecutive clock cycles the AXI scoreboard must stay drained before the run phase may end.
  localparam int unsigned HaltCycles         = 4;
  localparam int unsigned DrainTimeoutCycles = 100_000;

  top_chip_dv_env_cfg cfg;

  top_chip_dv_virtual_sequencer top_vsqr;

  mem_bkdr_util mem_bkdr_util_h[chip_mem_e];

  // Agents
  i2c_agent  m_i2c_agent;
  uart_agent m_uart_agent;
  spi_agent  m_spi_host_agent;
  spi_agent  m_spi_device_agent;
  jtag_agent m_jtag_agent;
  // Passive AXI monitors on the xbar host (CVA6) + device ports; each self-gets its
  // bus from its axi_vip_if's config_db entry and is passive in Monitor mode
  axi_agent m_mgr_axi[];
  axi_agent m_sub_axi[];
  // Subordinate with a memory on the rest-of-chip port, in place of the rest of the SoC
  axi_sub_agent m_rest_of_chip_axi_agent;
  // Active manager driving the CVA6 host port through axi_driver_to_cva6_bridge. Only built when
  // the bridge replaces CVA6.
  axi_mgr_agent m_cva6_axi_agent;
  // Active manager on the external mailbox port, in place of the rest of the SoC
  axi_mgr_agent m_mailbox_ext_axi_agent;

  top_chip_dv_axi_scoreboard m_axi_scb;

  // Standard SV/UVM methods
  extern function new(string name = "", uvm_component parent = null);
  extern function void build_phase(uvm_phase phase);
  extern function void connect_phase(uvm_phase phase);
  // Run the register layer of each active AXI manager agent for the whole test, so that frontdoor
  // accesses through cfg.ral and cfg.mailbox_ext_ral reach the chip
  extern task run_phase(uvm_phase phase);

  // Class specific methods
  extern task load_memories();

  // Block until the AXI scoreboard has matched every transaction it observed, held stable for
  // HaltCycles, so the run phase cannot end with a transaction half-observed. Gives up after
  // DrainTimeoutCycles with an error rather than silently tolerating it.
  extern task wait_for_axi_idle();
endclass : top_chip_dv_env


function top_chip_dv_env::new(string name = "", uvm_component parent = null);
  super.new(name, parent);
endfunction : new

function void top_chip_dv_env::build_phase(uvm_phase phase);
  axi_vif_t cva6_axi_vif;

  super.build_phase(phase);

  foreach (CHIP_MEM_LIST[i]) begin
    string inst = $sformatf("mem_bkdr_util[%0s]", CHIP_MEM_LIST[i].name());

    if (!uvm_config_db#(mem_bkdr_util)::get(this, "", inst, mem_bkdr_util_h[CHIP_MEM_LIST[i]])) begin
      `uvm_fatal(`gfn, {"failed to get ", inst, " from uvm_config_db"})
    end
  end

  // Get the handle to the SW log monitor (for compatible SW images)
  if (!uvm_config_db#(virtual sw_logger_if)::get(this, "", "sw_logger_vif", cfg.sw_logger_vif)) begin
    `uvm_fatal(`gfn, "failed to get sw_logger_vif from uvm_config_db")
  end

  // Get the GPIO VIF handle
  if (!uvm_config_db#(virtual pins_if #(NUM_GPIOS))::get(this, "", "gpio_vif", cfg.gpio_vif)) begin
    `uvm_fatal(`gfn, "Failed to retrieve gpio_vif from uvm_config_db")
  end

  // Get the power good VIF handle
  if (!uvm_config_db#(virtual pins_if #(1))::get(this, "", "power_main_vif", cfg.power_main_vif)) begin
    `uvm_fatal(`gfn, "Failed to retrieve power_main_vif from uvm_config_db")
  end

  // Get the key VIF handle
  if (!uvm_config_db#(
    virtual pins_if #(top_port_interface_pkg::KeyWidth)
  )::get(this, "", "key_vif", cfg.key_vif)) begin
    `uvm_fatal(`gfn, "Failed to retrieve key_vif from uvm_config_db")
  end

  // Get the rollback counter VIF handle
  if (!uvm_config_db#(
    virtual pins_if #(top_port_interface_pkg::RollbackCounterWidth)
  )::get(this, "", "rollback_counter_vif", cfg.rollback_counter_vif)) begin
    `uvm_fatal(`gfn, "Failed to retrieve rollback_counter_vif from uvm_config_db")
  end

  // Initialize the sw logger interface.
  foreach (cfg.mem_image_files[i]) begin
    if (i inside {ChipMemSRAM, ChipMemDRAM}) begin
      cfg.sw_logger_vif.add_sw_log_db(cfg.mem_image_files[i]);
    end
  end

  cfg.sw_logger_vif.ready();

  // Get the handle to the SW test status monitor
  if (!uvm_config_db#(virtual sw_test_status_if)::get(this, "", "sw_test_status_vif", cfg.sw_test_status_vif)) begin
    `uvm_fatal(`gfn, "failed to get sw_test_status_vif from uvm_config_db")
  end

  if (!uvm_config_db#(virtual clk_rst_if)::get(this, "", "sys_clk_if", cfg.sys_clk_vif)) begin
    `uvm_fatal(`gfn, "Cannot get sys_clk_vif")
  end

  if (!uvm_config_db#(virtual rom_check_if)::get(this, "", "rom_check_vif",
                                                 cfg.rom_check_vif)) begin
    `uvm_fatal(`gfn, "failed to get rom_check_vif from uvm_config_db")
  end

  if (!uvm_config_db#(virtual pins_if #(1))::get(this, "", "mailbox_ext_irq_vif",
                                                 cfg.mailbox_ext_irq_vif)) begin
    `uvm_fatal(`gfn, "failed to get mailbox_ext_irq_vif from uvm_config_db")
  end

  if (!uvm_config_db#(virtual pins_if #(1))::get(this, "", "debug_en_vif",
                                                 cfg.debug_en_vif)) begin
    `uvm_fatal(`gfn, "failed to get debug_en_vif from uvm_config_db")
  end

  // Instantiate I2C agent
  m_i2c_agent = i2c_agent::type_id::create("m_i2c_agent", this);
  uvm_config_db#(i2c_agent_cfg)::set(this, "m_i2c_agent", "cfg", cfg.m_i2c_agent_cfg);

  // Instantiate UART agent
  m_uart_agent = uart_agent::type_id::create("m_uart_agent", this);
  uvm_config_db#(uart_agent_cfg)::set(this, "m_uart_agent*", "cfg", cfg.m_uart_agent_cfg);

  // Instantiate the SPI agent driving the SPI device as an SPI host
  m_spi_host_agent = spi_agent::type_id::create("m_spi_host_agent", this);
  uvm_config_db#(spi_agent_cfg)::set(this, "m_spi_host_agent*", "cfg", cfg.m_spi_host_agent_cfg);

  // Instantiate the SPI agent answering the SPI host as an SPI device
  m_spi_device_agent = spi_agent::type_id::create("m_spi_device_agent", this);
  uvm_config_db#(spi_agent_cfg)::set(this, "m_spi_device_agent*", "cfg",
                                     cfg.m_spi_device_agent_cfg);

  // Instantiate the JTAG agent driving the debug module TAP as a debugger
  m_jtag_agent = jtag_agent::type_id::create("m_jtag_agent", this);
  uvm_config_db#(jtag_agent_cfg)::set(this, "m_jtag_agent*", "cfg", cfg.m_jtag_agent_cfg);

  m_mgr_axi = new[top_pkg::AxiXbarHosts];
  m_mgr_axi[top_pkg::CVA6]    = axi_agent::type_id::create("m_mgr_axi_CVA6", this);
  m_mgr_axi[top_pkg::DM_HOST] = axi_agent::type_id::create("m_mgr_axi_DM_HOST", this);

  m_sub_axi = new[top_pkg::AxiXbarDevices];
  m_sub_axi[top_pkg::RomCtrlMem]       = axi_agent::type_id::create("m_sub_axi_RomCtrlMem", this);
  m_sub_axi[top_pkg::SRAM]             = axi_agent::type_id::create("m_sub_axi_SRAM", this);
  m_sub_axi[top_pkg::DM_DEV]           = axi_agent::type_id::create("m_sub_axi_DM_DEV", this);
  m_sub_axi[top_pkg::Mailbox]          = axi_agent::type_id::create("m_sub_axi_Mailbox", this);
  m_sub_axi[top_pkg::TopPortInterface] = axi_agent::type_id::create("m_sub_axi_TopPortInterface", this);
  m_sub_axi[top_pkg::RestOfChip]       = axi_agent::type_id::create("m_sub_axi_RestOfChip", this);
  m_sub_axi[top_pkg::TlCrossbar]       = axi_agent::type_id::create("m_sub_axi_TlCrossbar", this);
  m_sub_axi[top_pkg::DRAM]             = axi_agent::type_id::create("m_sub_axi_DRAM", this);

  // The agent takes its bus as vif from uvm_config_db, and answers with the default configuration
  m_rest_of_chip_axi_agent = axi_sub_agent::type_id::create("m_rest_of_chip_axi_agent", this);

  // When the axi_driver_to_cva6_bridge replaces CVA6, its axi_vip_if publishes the bus in Manager
  // mode and the agent drives it. Nothing publishes it otherwise, so the agent stays null.
  if (uvm_config_db#(axi_vif_t)::get(this, "m_cva6_axi_agent", "vif", cva6_axi_vif)) begin
    m_cva6_axi_agent = axi_mgr_agent::type_id::create("m_cva6_axi_agent", this);
    m_cva6_axi_agent.set_vif(cva6_axi_vif);
  end

  // The agent takes its bus as vif from uvm_config_db
  m_mailbox_ext_axi_agent = axi_mgr_agent::type_id::create("m_mailbox_ext_axi_agent", this);

  m_axi_scb     = top_chip_dv_axi_scoreboard::type_id::create("m_axi_scb", this);
  m_axi_scb.cfg = cfg;

  uvm_config_db#(top_chip_dv_env_cfg)::set(this, "", "cfg", cfg);

  top_vsqr                 = top_chip_dv_virtual_sequencer::type_id::create("top_vsqr", this);
  top_vsqr.cfg             = cfg;
  top_vsqr.mem_bkdr_util_h = mem_bkdr_util_h;
endfunction : build_phase

function void top_chip_dv_env::connect_phase(uvm_phase phase);
  super.connect_phase(phase);
  // Track specific agent sequencers in the virtual sequencer.
  // Allows virtual sequences to use the agents to drive RX items.
  top_vsqr.uart_sqr       = m_uart_agent.sequencer;
  top_vsqr.i2c_sqr        = m_i2c_agent.sequencer;
  top_vsqr.spi_host_sqr   = m_spi_host_agent.sequencer;
  top_vsqr.spi_device_sqr = m_spi_device_agent.sequencer;
  if (m_cva6_axi_agent != null) begin
    top_vsqr.cva6_axi_sqr = m_cva6_axi_agent.get_sequencer();
    cfg.ral.default_map.set_sequencer(m_cva6_axi_agent.get_register_layering_sequencer(),
                                      m_cva6_axi_agent.get_reg_adapter());
  end
  cfg.mailbox_ext_ral.default_map.set_sequencer(
      m_mailbox_ext_axi_agent.get_register_layering_sequencer(),
      m_mailbox_ext_axi_agent.get_reg_adapter());

  // Connect monitor output to matching FIFO in the virtual sequencer.
  // Allows virtual sequences to check TX items.
  m_uart_agent.monitor.tx_analysis_port.connect(top_vsqr.uart_tx_fifo.analysis_export);

  // Grab the read transfer item
  m_i2c_agent.monitor.controller_mode_rd_item_port.connect(top_vsqr.i2c_rd_xfer_fifo.analysis_export);
  m_rest_of_chip_axi_agent.m_transaction_port.connect(
      top_vsqr.rest_of_chip_axi_fifo.analysis_export);

  // Connect Monitors to scoreboard
  m_mgr_axi[top_pkg::CVA6].m_transaction_port.connect(m_axi_scb.mgr0_cva6_imp);
  m_mgr_axi[top_pkg::DM_HOST].m_transaction_port.connect(m_axi_scb.mgr1_dm_host_imp);
  m_sub_axi[top_pkg::RomCtrlMem].m_transaction_port.connect(m_axi_scb.sub0_romctrlmem_imp);
  m_sub_axi[top_pkg::SRAM].m_transaction_port.connect(m_axi_scb.sub1_sram_imp);
  m_sub_axi[top_pkg::Mailbox].m_transaction_port.connect(m_axi_scb.sub2_mailbox_imp);
  m_sub_axi[top_pkg::TlCrossbar].m_transaction_port.connect(m_axi_scb.sub3_tlcrossbar_imp);
  m_sub_axi[top_pkg::DRAM].m_transaction_port.connect(m_axi_scb.sub4_dram_imp);
  m_sub_axi[top_pkg::DM_DEV].m_transaction_port.connect(m_axi_scb.sub5_dm_dev_imp);
  m_sub_axi[top_pkg::RestOfChip].m_transaction_port.connect(m_axi_scb.sub6_restofchip_imp);
  m_sub_axi[top_pkg::TopPortInterface].m_transaction_port.connect(m_axi_scb.sub7_top_port_interface_imp);

  // Flush the scoreboard on AXI fabric reset (all taps share it, so one reset monitor suffices).
  m_mgr_axi[top_pkg::CVA6].get_reset_monitor().m_analysis_port.connect(m_axi_scb.reset_imp);
endfunction : connect_phase

task top_chip_dv_env::run_phase(uvm_phase phase);
  super.run_phase(phase);
  // Each layer never returns, so it runs in its own thread to let run_phase return. It waits for
  // register accesses without holding an objection, so it cannot keep the run phase open.
  if (m_cva6_axi_agent != null) begin
    fork
      m_cva6_axi_agent.run_layered_register_vseq();
    join_none
  end
  fork
    m_mailbox_ext_axi_agent.run_layered_register_vseq();
  join_none
endtask : run_phase

task top_chip_dv_env::load_memories();
  foreach (cfg.mem_image_files[m]) begin
    if (cfg.mem_image_files[m] != "") begin
      `uvm_info(`gfn, $sformatf("Initializing memory %s with image %s", m.name(), cfg.mem_image_files[m]), UVM_LOW)

      mem_bkdr_util_h[m].load_mem_from_file(cfg.mem_image_files[m]);
    end
  end
endtask : load_memories

task top_chip_dv_env::wait_for_axi_idle();
  int unsigned stable = 0;
  int unsigned waited = 0;

  // Wait for the scoreboard to have matched everything it has seen. CVA6 keeps fetching after the
  // SW test signals its result, so the fabric never goes fully quiet. The only thing that can
  // trip check_phase is a half-observed transaction -- seen at the manager but not the subordinate,
  // or the reverse, which is exactly what is_drained() reports. One still in flight that neither
  // side has observed leaves no leftover behind, so it does not need waiting for.
  while (stable < HaltCycles) begin
    cfg.sys_clk_vif.wait_clks(1);
    if (++waited > DrainTimeoutCycles) begin
      `uvm_error("AXI_DRAIN_TIMEOUT",
                 $sformatf({"AXI scoreboard did not drain within %0d cycles; check_phase will ",
                            "report anything left unmatched"},
                           DrainTimeoutCycles))
      return;
    end
    stable = m_axi_scb.is_drained() ? (stable + 1) : 0;
  end

  m_axi_scb.stop_recording();
endtask : wait_for_axi_idle
