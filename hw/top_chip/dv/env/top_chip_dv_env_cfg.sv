// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class top_chip_dv_env_cfg extends uvm_object;
  string mem_image_files[chip_mem_e];
  longint unsigned sys_timeout_cycles = 20_000_000;

  // External interfaces
  virtual clk_rst_if        sys_clk_vif;

  // GPIO Pads interface
  virtual pins_if #(NUM_GPIOS) gpio_vif;

  // Power good indication interface
  virtual pins_if #(1) power_main_vif;

  // Key pads interface
  virtual pins_if #(top_port_interface_pkg::KeyWidth) key_vif;

  // Rollback counter pads interface
  virtual pins_if #(top_port_interface_pkg::RollbackCounterWidth) rollback_counter_vif;

  // Software logging & status interfaces
  virtual sw_logger_if      sw_logger_vif;
  virtual sw_test_status_if sw_test_status_vif;

  // Result of the boot-time ROM check and pwrmgr's fetch enable
  virtual rom_check_if rom_check_vif;

  // Interrupt the mailbox raises on mailbox_ext_irq_o for the external port
  virtual pins_if #(1) mailbox_ext_irq_vif;

  // Pin driving debug_en_i
  virtual pins_if #(1) debug_en_vif;

  // Value of debug_en_i
  //
  // The chip samples debug_en_i as it leaves reset and must only see it change while it is held in
  // reset (doc/ref/arch.md, Top-level interface), so top_chip_dv_base_vseq::apply_reset() applies
  // it after asserting the reset.
  bit debug_en = 1'b1;

  // Whether the AXI scoreboard should compare any transaction during the test
  //
  // When set, the scoreboard reports a run that ends without comparing any, since that means its
  // monitors saw nothing. A test in which every manager access should stall clears it, and the
  // scoreboard then reports any transaction it compared instead.
  bit exp_axi_traffic = 1'b1;

  // External interface agent configs
  rand uart_agent_cfg    m_uart_agent_cfg;
  rand i2c_agent_cfg     m_i2c_agent_cfg;
  rand spi_agent_cfg     m_spi_host_agent_cfg;
  rand spi_agent_cfg     m_spi_device_agent_cfg;
  rand jtag_agent_cfg    m_jtag_agent_cfg;

  // Register model of the chip
  //
  // A frontdoor access through the model needs the testbench to drive the bus that CVA6 normally
  // drives. Tests that do this select the axi_driver_to_cva6_bridge build mode in
  // top_chip_sim_cfg.hjson, which defines SWAP_CVA6_WITH_AXI_DRIVER so that tb/tb_cfg.sv replaces
  // CVA6 with axi_driver_to_cva6_bridge, an AXI manager agent on the same ports. The environment
  // then connects the model to that agent. In the default build CVA6 runs software and only
  // backdoor accesses through the model work.
  top_chip_reg_block ral;

  // Register model of the mailbox as the external mailbox port addresses it
  //
  // The AXI manager agent on that port, m_mailbox_ext_axi_agent in the environment, carries every
  // frontdoor access through this model.
  mailbox_reg_block mailbox_ext_ral;

  // Register model of the debug module as a debugger reaches it through the JTAG DMI
  //
  // Each register has a frontdoor that carries the access over m_jtag_agent_cfg's JTAG agent.
  jtag_dmi_reg_block jtag_dmi_ral;

  `uvm_object_utils_begin(top_chip_dv_env_cfg)
  `uvm_object_utils_end

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Class specific methods
  extern function void initialize();
  extern function void get_mem_image_files_from_plusargs();
endclass : top_chip_dv_env_cfg


function top_chip_dv_env_cfg::new(string name = "");
  super.new(name);
endfunction : new

function void top_chip_dv_env_cfg::initialize();
  get_mem_image_files_from_plusargs();

  // Create UART agent config obj
  m_uart_agent_cfg               = uart_agent_cfg::type_id::create("m_uart_agent_cfg");
  // Do not create UART agent fcov in chip level test
  m_uart_agent_cfg.en_cov        = 0;
  // Configuration is required to perform meaningful monitoring
  m_uart_agent_cfg.en_tx_monitor = 0;
  m_uart_agent_cfg.en_rx_monitor = 0;

  // Create I2C agent config object
  m_i2c_agent_cfg = i2c_agent_cfg::type_id::create("m_i2c_agent_cfg");

  // Disable functional coverage collection for chip level
  m_i2c_agent_cfg.en_cov = 0;

  // Create the config object of the SPI agent driving the SPI device as an SPI host
  m_spi_host_agent_cfg         = spi_agent_cfg::type_id::create("m_spi_host_agent_cfg");
  m_spi_host_agent_cfg.if_mode = dv_utils_pkg::Host;
  m_spi_host_agent_cfg.en_cov  = 0;

  // Create the config object of the SPI agent answering the SPI host as an SPI device
  m_spi_device_agent_cfg         = spi_agent_cfg::type_id::create("m_spi_device_agent_cfg");
  m_spi_device_agent_cfg.if_mode = dv_utils_pkg::Device;
  m_spi_device_agent_cfg.en_cov  = 0;

  // Create the config object of the JTAG agent driving the debug module TAP as a debugger
  m_jtag_agent_cfg        = jtag_agent_cfg::type_id::create("m_jtag_agent_cfg");
  m_jtag_agent_cfg.ir_len = DM_JTAG_IR_LEN;
  m_jtag_agent_cfg.en_cov = 0;

  // The model holds absolute chip addresses, so it is built at base address 0
  ral = top_chip_reg_block::type_id::create("ral");
  ral.build(.base_addr(0), .csr_excl(null));
  ral.lock_model();

  mailbox_ext_ral = mailbox_reg_block::type_id::create("mailbox_ext_ral");
  mailbox_ext_ral.build(.base_addr(top_pkg::MailboxExtBaseAddr), .csr_excl(null));
  mailbox_ext_ral.lock_model();

  jtag_dmi_ral = create_jtag_dmi_reg_block(m_jtag_agent_cfg);
endfunction : initialize

function void top_chip_dv_env_cfg::get_mem_image_files_from_plusargs();
  foreach (CHIP_MEM_LIST[i]) begin
    string image_file;
    string plusarg;

    plusarg = $sformatf("%s_image_file=%%s", CHIP_MEM_LIST[i].name());
    `uvm_info(`gfn, $sformatf("Looking for image for memory %s with plus arg %s", CHIP_MEM_LIST[i].name(), plusarg), UVM_LOW);

    if ($value$plusargs(plusarg, image_file)) begin
      mem_image_files[CHIP_MEM_LIST[i]] = image_file;
      `uvm_info(`gfn, $sformatf("Got image file %s for memory %s",
        image_file, CHIP_MEM_LIST[i].name()), UVM_MEDIUM)
    end
  end
endfunction : get_mem_image_files_from_plusargs
