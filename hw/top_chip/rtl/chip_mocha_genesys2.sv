// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

module chip_mocha_genesys2 #(
  parameter RomInitFile  = "",
  parameter SramInitFile = ""
) (
  // Onboard 200MHz oscillator
  input  logic sysclk_200m_ni,
  input  logic sysclk_200m_pi,

  // External reset
  input  logic ext_rst_ni,
  input  logic ftdi_rst_ni,

  // GPIO - enough for the user switches and LEDs as a starting point
  input  logic [8:0] gpio_i,
  output logic [7:0] gpio_o,

  // UART
  input  logic uart_rx_i,
  output logic uart_tx_o,

  // I^2C - PMOD Header "JA"
  inout  logic i2c_scl_io,
  inout  logic i2c_sda_io,

  // SPI Device
  input  logic spi_device_sck_i,
  input  logic spi_device_csb_i,
  input  logic spi_device_sd_i,
  output logic spi_device_sd_o,
  output logic spien,

  // SPI Host
  output logic spi_host_sck_o,
  output logic spi_host_csb_o,
  input  logic spi_host_sd_i,
  output logic spi_host_sd_o,
  input  logic sd_cd,
  output logic sd_reset,
  // SPI Host signal copies for external logic analyser on PMOD "JB"
  output logic spi_host_sck_o_dbg_o,
  output logic spi_host_csb_o_dbg_o,
  output logic spi_host_sd_i_dbg_o,
  output logic spi_host_sd_o_dbg_o,

  // DDR3
  inout  wire  [31:0] ddr3_dq,
  inout  wire  [ 3:0] ddr3_dqs_n,
  inout  wire  [ 3:0] ddr3_dqs_p,
  output logic [14:0] ddr3_addr,
  output logic [ 2:0] ddr3_ba,
  output logic        ddr3_ras_n,
  output logic        ddr3_cas_n,
  output logic        ddr3_we_n,
  output logic        ddr3_reset_n,
  output logic [ 0:0] ddr3_ck_p,
  output logic [ 0:0] ddr3_ck_n,
  output logic [ 0:0] ddr3_cke,
  output logic [ 0:0] ddr3_cs_n,
  output logic [ 3:0] ddr3_dm,
  output logic [ 0:0] ddr3_odt,

  // Ethernet RGMII
  output logic       eth_phyrst_n,
  input  logic       eth_rx_clk,
  input  logic       eth_rx_ctl,
  input  logic [3:0] eth_rx_d,
  output logic       eth_tx_clk,
  output logic       eth_tx_en,
  output logic [3:0] eth_tx_d,
  output logic       eth_mdc,
  inout  logic       eth_mdio,

  // Debug JTAG
  input  logic jtag_tck,
  input  logic jtag_tms,
  input  logic jtag_tdi,
  output logic jtag_tdo,
  input  logic jtag_trst_n
);
  // Local parameters
  localparam int unsigned InitialResetCycles = 4;

  // Rest of chip AXI crossbar configuration
  localparam axi_pkg::xbar_cfg_t xbar_cfg = '{
    NoSlvPorts:         int'(top_pkg::RestOfChipAxiXbarHosts),
    NoMstPorts:         int'(top_pkg::RestOfChipAxiXbarDevices),
    MaxMstTrans:        32'd10,
    MaxSlvTrans:        32'd6,
    FallThrough:        1'b0,
    LatencyMode:        axi_pkg::CUT_ALL_AX,
    PipelineStages:     32'd1,
    AxiIdWidthSlvPorts: int'(top_pkg::AxiDevIdWidth),
    AxiIdUsedSlvPorts:  32'd1,
    UniqueIds:          1'b0,
    AxiAddrWidth:       int'(top_pkg::AxiAddrWidth),
    AxiDataWidth:       int'(top_pkg::AxiDataWidth),
    NoAddrRules:        int'(top_pkg::RestOfChipAxiXbarDevices)
  };

  // Rest of chip AXI crossbar address mapping
  axi_pkg::xbar_rule_64_t [xbar_cfg.NoAddrRules-1:0] addr_map;
  assign addr_map = '{
    '{ idx: top_pkg::Ethernet, start_addr: top_pkg::EthernetBase, end_addr: top_pkg::EthernetBase + top_pkg::EthernetLength }
  };

  // Internal clock signals
  logic clk_cfg;       // Free-running configuration clock
  logic clk_200m;      // 200 MHz clock from MIG
  logic clk_50m;       // 50 MHz mocha clock generated from clk_200m
  logic clk_125m;      // 125 MHz ethernet clock generated from clk_200m
  logic clk_125m_quad; // 125 MHz quadrature ethernet clock generated from clk_200m

  // Internal reset signals
  logic fpga_rst_n_sync_cfg;     // FPGA initial reset, initial assertion, deassertion sync to clk_cfg
  logic mig_rst_n_sync_cfg;      // MIG system reset, async assertion, deassertion sync to clk_cfg
  logic mig_axi_rst_n_sync_200m; // MIG AXI reset, async assertion, deassertion sync to clk_200m
  logic rst_n_sync_50m;          // Mocha top reset, async assertion, deassertion sync to clk_50m
  logic rst_n_sync_assert_50m;   // Mocha top synchronous reset, assertion and deassertion sync to clk_50m
  logic eth_rst_n_sync_125m;     // Ethernet MAC reset, async assertion, deassertion sync to clk_125m

  // Initial reset shift register
  (* srl_style = "srl_reg" *) logic [InitialResetCycles-1:0] fpga_rst_n_shreg;

  // PLL lock signal
  logic pll_locked;

  // Output buffer value+enable signals and
  // bi-directional buffer input+output+direction signals
  logic [31:0] gpio_outputs;
  logic [31:0] gpio_en_outputs;
  logic        i2c_scl_input,     i2c_sda_input;
  logic        i2c_scl_output,    i2c_sda_output;
  logic        i2c_scl_en_output, i2c_sda_en_output;
  logic [3:0]  qspi_device_sdo;
  logic [3:0]  qspi_device_sdo_en;
  logic        spi_host_sck_output,    spi_host_csb_output;
  logic        spi_host_sck_en_output, spi_host_csb_en_output;
  logic [3:0]  spi_host_sd_output;
  logic [3:0]  spi_host_sd_en_output;

  // Noise source signals
  logic                                      rng_enable;
  logic                                      rng_valid;
  logic [top_pkg::EntropySrcRngBusWidth-1:0] rng_bits;

  // AXI signals
  // Tag controller to CDC FIFO, synchronous to u_top_chip_system.clkmgr_clocks.clk_main_infra
  top_pkg::axi_dram_req_t  dram_req;
  top_pkg::axi_dram_resp_t dram_resp;
  // CDC FIFO to MIG, synchronous to clk_200m
  top_pkg::axi_dram_req_t  mig_req;
  top_pkg::axi_dram_resp_t mig_resp;
  // Rest of chip AXI crossbar host and devices
  top_pkg::axi_dev_req_t  [xbar_cfg.NoSlvPorts-1:0] xbar_host_req;
  top_pkg::axi_dev_resp_t [xbar_cfg.NoSlvPorts-1:0] xbar_host_resp;
  top_pkg::axi_dev_req_t  [xbar_cfg.NoMstPorts-1:0] xbar_device_req;
  top_pkg::axi_dev_resp_t [xbar_cfg.NoMstPorts-1:0] xbar_device_resp;

  // Ethernet interrupt line
  logic ethernet_irq;

  // SW-DV window AXI subordinate memory interface acting as a sink
  top_pkg::axi_dev_req_t            sw_dv_req;
  top_pkg::axi_dev_resp_t           sw_dv_resp;
  logic                             hw_id_mem_req;
  logic                             hw_id_mem_req_q;
  logic                             hw_id_mem_we;
  logic [top_pkg::AxiAddrWidth-1:0] hw_id_mem_addr;
  logic [top_pkg::AxiDataWidth-1:0] hw_id_mem_rdata;
  logic                             hw_id_sel_q;

  // Clock generation
  clkgen_xil7series u_clk_gen (
    .clk_200m_i      (clk_200m),
    .clk_cfg_o       (clk_cfg),
    .pll_locked_o    (pll_locked),
    .clk_50m_o       (clk_50m),
    .clk_125m_o      (clk_125m),
    .clk_125m_quad_o (clk_125m_quad)
  );

  assign spien = 1;

  // FPGA initial reset logic
  // Provides an initial reset pulse for reset synchronisers even if
  // external reset is never asserted.
  initial fpga_rst_n_shreg = '0;

  always_ff @(posedge clk_cfg) begin
    fpga_rst_n_shreg <= {1'b1, fpga_rst_n_shreg[InitialResetCycles-1:1]};
  end

  assign fpga_rst_n_sync_cfg = fpga_rst_n_shreg[0];

  // SD Card reset/power-switch - unused for now.
  // Drive low to switch the SD card power ON, or high to switch power OFF.
  // Connect this up to a GPIO output if we have SD card reliability issues.
  assign sd_reset = 1'b0;

  // External reset synchroniser
  // Synchronisation is required here because the external reset is used in logic here,
  // before it goes through the synchronisers in rstmgr.
  // Use asynchronous assertion with synchronous deassertion.
  prim_flop_2sync #(
    .Width      (1),
    .ResetValue ('0)
  ) u_mig_rst_sync_cfg (
    .clk_i  (clk_cfg),
    .rst_ni (ext_rst_ni & ftdi_rst_ni & fpga_rst_n_sync_cfg),
    .d_i    (1'b1),
    .q_o    (mig_rst_n_sync_cfg)
  );

  prim_flop_2sync #(
    .Width      (1),
    .ResetValue ('0)
  ) u_rst_sync_50m (
    .clk_i  (clk_50m),
    .rst_ni (ext_rst_ni & ftdi_rst_ni & fpga_rst_n_sync_cfg),
    .d_i    (1'b1),
    .q_o    (rst_n_sync_50m)
  );

  prim_flop_2sync #(
    .Width      (1),
    .ResetValue ('0)
  ) u_mig_axi_rst_sync_200m (
    .clk_i  (clk_200m),
    .rst_ni (u_top_chip_system.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]),
    .d_i    (1'b1),
    .q_o    (mig_axi_rst_n_sync_200m)
  );

  prim_flop_2sync #(
    .Width      (1),
    .ResetValue ('0)
  ) u_eth_rst_sync_125m (
    .clk_i  (clk_125m),
    .rst_ni (u_top_chip_system.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]),
    .d_i    (1'b1),
    .q_o    (eth_rst_n_sync_125m)
  );

  // Additional synchroniser for generating synchronous Mocha top reset
  // This prevents asynchronous assertion of Mocha reset which can cause
  // timing violations for BRAM input signals and corrupt the ROM contents
  prim_flop_2sync #(
    .Width      (1),
    .ResetValue ('0)
  ) u_rst_sync_assert_50m (
    .clk_i  (clk_50m),
    .rst_ni (1'b1), // Intentionally not reset
    .d_i    (rst_n_sync_50m),
    .q_o    (rst_n_sync_assert_50m)
  );

  // CHERI Mocha top
  top_chip_system #(
    .SramInitFile(SramInitFile),
    .RomInitFile (RomInitFile)
  ) u_top_chip_system (
    // Clock and reset
    .clk_i    (clk_50m),
    .rst_ni   (rst_n_sync_assert_50m),

    // Main power good indication
    .power_main_ok_i (1'b1),

    // GPIO
    .gpio_i    ({sd_cd, 31'(gpio_i)}),
    .gpio_o    (gpio_outputs),
    .gpio_en_o (gpio_en_outputs),

    // UART
    .uart_rx_i,
    .uart_tx_o,

    // I^2C
    .i2c_scl_i    (i2c_scl_input),
    .i2c_scl_o    (i2c_scl_output),
    .i2c_scl_en_o (i2c_scl_en_output),
    .i2c_sda_i    (i2c_sda_input),
    .i2c_sda_o    (i2c_sda_output),
    .i2c_sda_en_o (i2c_sda_en_output),

    // Mailbox
    .axi_mailbox_req_i   ('0),
    .axi_mailbox_resp_o  ( ),
    .mailbox_ext_irq_o   ( ),

    // SPI device
    .spi_device_sck_i     (spi_device_sck_i),
    .spi_device_csb_i     (spi_device_csb_i),
    .spi_device_sd_o      (qspi_device_sdo),
    .spi_device_sd_en_o   (qspi_device_sdo_en),
    .spi_device_sd_i      ({3'h0, spi_device_sd_i}), // SPI COPI = QSPI DQ0
    .spi_device_tpm_csb_i ('0),

    // SPI host
    .spi_host_sck_o    (spi_host_sck_output),
    .spi_host_sck_en_o (spi_host_sck_output_en),
    .spi_host_csb_o    (spi_host_csb_output),
    .spi_host_csb_en_o (spi_host_csb_output_en),
    .spi_host_sd_o     (spi_host_sd_output),
    .spi_host_sd_en_o  (spi_host_sd_en_output),
    .spi_host_sd_i     ({2'b00, spi_host_sd_i, 1'b0}), // SPI CIPO = QSPI DQ1

    // Entropy source
    .entropy_src_rng_enable_o (rng_enable),
    .entropy_src_rng_valid_i  (rng_valid),
    .entropy_src_rng_bits_i   (rng_bits),

    // DRAM
    .dram_req_o  (dram_req),
    .dram_resp_i (dram_resp),

    // SW-DV window AXI
    .sw_dv_req_o  (sw_dv_req),
    .sw_dv_resp_i (sw_dv_resp),

    // Rest of chip AXI
    .rest_of_chip_req_o  (xbar_host_req[top_pkg::MochaAXICrossbar]),
    .rest_of_chip_resp_i (xbar_host_resp[top_pkg::MochaAXICrossbar]),

    // Ethernet IRQ
    .ethernet_irq_i (ethernet_irq),

    // Debug module JTAG tie-off
    .dm_jtag_tck    (jtag_tck),
    .dm_jtag_tms    (jtag_tms),
    .dm_jtag_tdi    (jtag_tdi),
    .dm_jtag_tdo    (jtag_tdo),
    .dm_jtag_trst_n (jtag_trst_n & rst_n_sync_assert_50m),

    // Testing control
    .debug_en_i (1'b1),

    // Manual DFT signals
    .scan_clk_i  (1'b0),
    .scan_rst_ni (1'b1),
    .scanmode_i  (prim_mubi_pkg::MuBi4False),
    .mbist_en_i  (1'b0),

    // Exposed encryption key
    .key_o ( ),

    // Rollback counter value
    .rollback_counter_i ('1),

    // RAM/ROM config tie-offs
    .cva6_icache_tag_cut_ram_cfg_i      ('{default: '{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}}),
    .cva6_icache_tag_cut_ram_cfg_rsp_o  ( ),
    .cva6_icache_data_cut_ram_cfg_i     ('{default: '{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}}),
    .cva6_icache_data_cut_ram_cfg_rsp_o ( ),
    .cva6_dcache_dir_ram_cfg_i          ('{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}),
    .cva6_dcache_dir_ram_cfg_rsp_o      ( ),
    .cva6_dcache_dir_user_ram_cfg_i     ('{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}),
    .cva6_dcache_dir_user_ram_cfg_rsp_o ( ),
    .cva6_dcache_data_ram_cfg_i         ('{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}),
    .cva6_dcache_data_ram_cfg_rsp_o     ( ),
    .tagctrl_root_dir_ram_cfg_i         ('{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}),
    .tagctrl_root_dir_ram_cfg_rsp_o     ( ),
    .tagctrl_root_data_ram_cfg_i        ('{default: '{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}}),
    .tagctrl_root_data_ram_cfg_rsp_o    ( ),
    .tagctrl_leaf_dir_ram_cfg_i         ('{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}),
    .tagctrl_leaf_dir_ram_cfg_rsp_o     ( ),
    .tagctrl_leaf_data_ram_cfg_i        ('{default: '{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}}),
    .tagctrl_leaf_data_ram_cfg_rsp_o    ( ),
    .sram_tag_ram_cfg_i                 (prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT),
    .sram_tag_ram_cfg_rsp_o             ( ),
    .sram_data_ram_cfg_i                (prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT),
    .sram_data_ram_cfg_rsp_o            ( ),
    .i2c_ram_cfg_i                      (prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT),
    .i2c_ram_cfg_rsp_o                  ( ),
    .spi_device_sys2spi_ram_cfg_i       (prim_ram_2p_pkg::RAM_2P_CFG_DEFAULT),
    .spi_device_sys2spi_ram_cfg_rsp_o   ( ),
    .spi_device_spi2sys_ram_cfg_i       (prim_ram_2p_pkg::RAM_2P_CFG_DEFAULT),
    .spi_device_spi2sys_ram_cfg_rsp_o   ( ),
    .rom_cfg_i                          (prim_rom_pkg::ROM_CFG_DEFAULT)
  );

  // GPIO tri-state output drivers
  // Instantiate for only the outputs connected to an FPGA pin
  for (genvar ii = 0; ii < 8; ii++) begin : gen_gpio_o
    OBUFT obuft (
      .I(gpio_outputs[ii]),
      .T(~gpio_en_outputs[ii]),
      .O(gpio_o[ii])
    );
  end

  // I^2C bi-directional buffers
  IOBUF i2c_scl_iobuf (
    .I (i2c_scl_output),      // system output / buffer internal input
    .T (~i2c_scl_en_output),  // system output enable / buffer tri-state enable
    .IO(i2c_scl_io),          // external FPGA pin / buffer external connection
    .O (i2c_scl_input)        // system input / buffer internal output
  );
  IOBUF i2c_sda_iobuf (
    .I (i2c_sda_output),
    .T (~i2c_sda_en_output),
    .IO(i2c_sda_io),
    .O (i2c_sda_input)
  );

  // SPI device tri-state output driver
  OBUFT spi_device_obuft (
    .I(qspi_device_sdo[1]),     // SPI CIPO = QSPI DQ1
    .T(~qspi_device_sdo_en[1]), // SPI CIPO = QSPI DQ1
    .O(spi_device_sd_o)
  );

  // SPI host tri-state output drivers
  OBUFT spi_host_sck_obuft (
    .I(spi_host_sck_output),
    .T(~spi_host_sck_output_en),
    .O(spi_host_sck_o)
  );
  OBUFT spi_host_csb_obuft (
    .I(spi_host_csb_output),
    .T(~spi_host_csb_output_en),
    .O(spi_host_csb_o)
  );
  // Legacy SPI present in SD cards does not allow bi-directional wires.
  // Work in standard mode where sd_o[0]=COPI and sd_i[1]=CIPO.
  // Other data outputs are unused.
  OBUFT spi_host_sd_obuft (
    .I(spi_host_sd_output[0]),     // SPI COPI = QSPI DQ0
    .T(~spi_host_sd_en_output[0]), // SPI COPI = QSPI DQ0
    .O(spi_host_sd_o)
  );
  // SPI Host signal copies for external logic analyser on PMOD "JB"
  assign spi_host_sd_i_dbg_o = spi_host_sd_i;
  OBUFT spi_host_sck_obuft_dbg (
    .I(spi_host_sck_output),
    .T(~spi_host_sck_output_en),
    .O(spi_host_sck_o_dbg_o)
  );
  OBUFT spi_host_csb_obuft_dbg (
    .I(spi_host_csb_output),
    .T(~spi_host_csb_output_en),
    .O(spi_host_csb_o_dbg_o)
  );
  OBUFT spi_host_sd_obuft_dbg (
    .I(spi_host_sd_output[0]),     // SPI COPI = QSPI DQ0
    .T(~spi_host_sd_en_output[0]), // SPI COPI = QSPI DQ0
    .O(spi_host_sd_o_dbg_o)
  );

  // Noise source
  rng u_rng(
    .clk_i  (u_top_chip_system.clkmgr_clocks.clk_io_infra),
    .rst_ni (u_top_chip_system.rstmgr_resets.rst_io_n[rstmgr_pkg::DomainMainSel]),

    // Entropy output bus
    .rng_enable_i (rng_enable),
    .rng_valid_o  (rng_valid),
    .rng_bits_o   (rng_bits)
  );

  // Async AXI FIFO from tag controller to MIG
  axi_cdc #(
    .aw_chan_t  (top_pkg::axi_dram_aw_chan_t),
    .w_chan_t   (top_pkg::axi_w_chan_t),
    .b_chan_t   (top_pkg::axi_dram_b_chan_t),
    .ar_chan_t  (top_pkg::axi_dram_ar_chan_t),
    .r_chan_t   (top_pkg::axi_dram_r_chan_t),
    .axi_req_t  (top_pkg::axi_dram_req_t),
    .axi_resp_t (top_pkg::axi_dram_resp_t),
    .LogDepth   (3),
    .SyncStages (2)   // Needs to be 2 for prim_flop_2sync
  ) u_mig_async_axi_fifo (
    .src_clk_i  (u_top_chip_system.clkmgr_clocks.clk_main_infra),
    .src_rst_ni (u_top_chip_system.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]),
    .src_req_i  (dram_req),
    .src_resp_o (dram_resp),
    .dst_clk_i  (clk_200m),
    .dst_rst_ni (mig_axi_rst_n_sync_200m),
    .dst_req_o  (mig_req),
    .dst_resp_i (mig_resp)
  );

  // DDR3 MIG
  // Part of the MIG (e.g. PHY) is not reset by mocha internal reset signals.
  // Therefore CVA6 may receive stray AXI responses after coming out of reset.
  // This is currently not handled.
  // TODO: Add handling of in-flight AXI requests when infrastructure is reset
  u_xlnx_mig_7_ddr3 u_ddr3_mig (
    // System clock input
    .sys_clk_p (sysclk_200m_pi),
    .sys_clk_n (sysclk_200m_ni),

    // System reset input
    // Asynchronous, at least 5ns
    .sys_rst (mig_rst_n_sync_cfg),

    // AXI interface reset input
    // Synchronous to ui_clk
    .aresetn (mig_axi_rst_n_sync_200m),

    // User interface clock and reset output
    .ui_clk          (clk_200m),
    .ui_clk_sync_rst ( ),

    // User interface signals
    .mmcm_locked         ( ),
    .init_calib_complete ( ),
    .device_temp         ( ),
    .app_sr_req          ('0),
    .app_ref_req         ('0),
    .app_zq_req          ('0),
    .app_sr_active       ( ),
    .app_ref_ack         ( ),
    .app_zq_ack          ( ),

    // DDR3 interface
    .ddr3_dq      (ddr3_dq),
    .ddr3_dqs_n   (ddr3_dqs_n),
    .ddr3_dqs_p   (ddr3_dqs_p),
    .ddr3_addr    (ddr3_addr),
    .ddr3_ba      (ddr3_ba),
    .ddr3_ras_n   (ddr3_ras_n),
    .ddr3_cas_n   (ddr3_cas_n),
    .ddr3_we_n    (ddr3_we_n),
    .ddr3_reset_n (ddr3_reset_n),
    .ddr3_ck_p    (ddr3_ck_p),
    .ddr3_ck_n    (ddr3_ck_n),
    .ddr3_cke     (ddr3_cke),
    .ddr3_cs_n    (ddr3_cs_n),
    .ddr3_dm      (ddr3_dm),
    .ddr3_odt     (ddr3_odt),

    // AXI interface
    // AXI write address channel
    .s_axi_awid    (mig_req.aw.id),
    .s_axi_awaddr  (mig_req.aw.addr[29:0]), // Implicit XOR with 0x8000_0000 for address translation
    .s_axi_awlen   (mig_req.aw.len),
    .s_axi_awsize  (mig_req.aw.size),
    .s_axi_awburst (mig_req.aw.burst),
    .s_axi_awlock  (mig_req.aw.lock),
    .s_axi_awcache (mig_req.aw.cache),
    .s_axi_awprot  (mig_req.aw.prot),
    .s_axi_awqos   (mig_req.aw.qos),
    .s_axi_awvalid (mig_req.aw_valid),
    .s_axi_awready (mig_resp.aw_ready),
    // mig_req.aw.region is unused
    // mig_req.aw.atop is unused
    // mig_req.aw.user is unused

    // AXI write data channel
    .s_axi_wdata  (mig_req.w.data),
    .s_axi_wstrb  (mig_req.w.strb),
    .s_axi_wlast  (mig_req.w.last),
    .s_axi_wvalid (mig_req.w_valid),
    .s_axi_wready (mig_resp.w_ready),

    // AXI write response channel
    .s_axi_bready (mig_req.b_ready),
    .s_axi_bid    (mig_resp.b.id),
    .s_axi_bresp  (mig_resp.b.resp),
    .s_axi_bvalid (mig_resp.b_valid),

    // AXI read address channel
    .s_axi_arid    (mig_req.ar.id),
    .s_axi_araddr  (mig_req.ar.addr[29:0]), // Implicit XOR with 0x8000_0000 for address translation
    .s_axi_arlen   (mig_req.ar.len),
    .s_axi_arsize  (mig_req.ar.size),
    .s_axi_arburst (mig_req.ar.burst),
    .s_axi_arlock  (mig_req.ar.lock),
    .s_axi_arcache (mig_req.ar.cache),
    .s_axi_arprot  (mig_req.ar.prot),
    .s_axi_arqos   (mig_req.ar.qos),
    .s_axi_arvalid (mig_req.ar_valid),
    .s_axi_arready (mig_resp.ar_ready),

    // AXI read data channel
    .s_axi_rready (mig_req.r_ready),
    .s_axi_rid    (mig_resp.r.id),
    .s_axi_rdata  (mig_resp.r.data),
    .s_axi_rresp  (mig_resp.r.resp),
    .s_axi_rlast  (mig_resp.r.last),
    .s_axi_rvalid (mig_resp.r_valid)
  );

  // AXI response fields not provided by the MIG are tied to 0
  assign mig_resp.b.user = '0;
  assign mig_resp.r.user = '0;

  // Rest of chip AXI crossbar
  axi_xbar #(
    .Cfg          ( xbar_cfg                   ),
    .ATOPs        ( 1'b0                       ),
    .slv_aw_chan_t( top_pkg::axi_dev_aw_chan_t ),
    .mst_aw_chan_t( top_pkg::axi_dev_aw_chan_t ),
    .w_chan_t     ( top_pkg::axi_w_chan_t      ),
    .slv_b_chan_t ( top_pkg::axi_dev_b_chan_t  ),
    .mst_b_chan_t ( top_pkg::axi_dev_b_chan_t  ),
    .slv_ar_chan_t( top_pkg::axi_dev_ar_chan_t ),
    .mst_ar_chan_t( top_pkg::axi_dev_ar_chan_t ),
    .slv_r_chan_t ( top_pkg::axi_dev_r_chan_t  ),
    .mst_r_chan_t ( top_pkg::axi_dev_r_chan_t  ),
    .slv_req_t    ( top_pkg::axi_dev_req_t     ),
    .slv_resp_t   ( top_pkg::axi_dev_resp_t    ),
    .mst_req_t    ( top_pkg::axi_dev_req_t     ),
    .mst_resp_t   ( top_pkg::axi_dev_resp_t    ),
    .rule_t       ( axi_pkg::xbar_rule_64_t    )
  ) u_rest_of_chip_axi_xbar (
    .clk_i                (u_top_chip_system.clkmgr_clocks.clk_main_infra),
    .rst_ni               (u_top_chip_system.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]),
    .test_i               (1'b0),
    .slv_ports_req_i      (xbar_host_req),
    .slv_ports_resp_o     (xbar_host_resp),
    .mst_ports_req_o      (xbar_device_req),
    .mst_ports_resp_i     (xbar_device_resp),
    .addr_map_i           (addr_map),
    .en_default_mst_port_i('0),
    .default_mst_port_i   ('0)
  );

  // Ethernet MAC wrapper
  ethernet_wrapper u_eth_wrapper (
    // Clocking and reset
    .clk_axi_i       (u_top_chip_system.clkmgr_clocks.clk_main_infra),
    .rst_axi_ni      (u_top_chip_system.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]),
    .clk_125m_i      (clk_125m),
    .clk_125m_quad_i (clk_125m_quad),
    .clk_200m_i      (clk_200m),
    .rst_eth_ni      (eth_rst_n_sync_125m),

    // AXI interface
    .axi_req_i  (xbar_device_req[top_pkg::Ethernet]),
    .axi_resp_o (xbar_device_resp[top_pkg::Ethernet]),

    // Interrupt out
    .ethernet_irq_o (ethernet_irq),

    // RGMII interface to PHY
    .eth_rgmii_rx_clk_i (eth_rx_clk),
    .eth_rgmii_rx_ctl_i (eth_rx_ctl),
    .eth_rgmii_rx_d_i   (eth_rx_d),
    .eth_rgmii_tx_clk_o (eth_tx_clk),
    .eth_rgmii_tx_en_o  (eth_tx_en),
    .eth_rgmii_tx_d_o   (eth_tx_d),
    .eth_rgmii_mdio_io  (eth_mdio),
    .eth_rgmii_mdc_o    (eth_mdc),

    // Ethernet PHY reset
    .eth_phy_reset_no   (eth_phyrst_n)
  );

  // SW-DV window: read-only HW_ID register.
  // Uses the same axi_to_mem + 1-cycle loopback pattern as sim_sram_axi_sink.
  // Writes are accepted and discarded. Reads return HwIdFpgaGenesys2 at offset +0x04, 0 elsewhere.
  axi_to_mem #(
    .axi_req_t    (top_pkg::axi_dev_req_t ),
    .axi_resp_t   (top_pkg::axi_dev_resp_t),
    .DataWidth    (top_pkg::AxiDataWidth  ),
    .AddrWidth    (top_pkg::AxiAddrWidth  ),
    .IdWidth      (top_pkg::AxiDevIdWidth ),
    .NumBanks     (1                      )
  ) u_hw_id_axi_to_mem (
    .clk_i        (u_top_chip_system.clkmgr_clocks.clk_main_infra                       ),
    .rst_ni       (u_top_chip_system.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]),
    .busy_o       (                                                                     ),
    .axi_req_i    (sw_dv_req                                                            ),
    .axi_resp_o   (sw_dv_resp                                                           ),
    .mem_req_o    (hw_id_mem_req                                                        ),
    .mem_gnt_i    (1'b1                                                                 ),
    .mem_addr_o   (hw_id_mem_addr                                                       ),
    .mem_wdata_o  (                                                                     ),  // Ignored: RO register
    .mem_strb_o   (                                                                     ),  // Ignored: RO register
    .mem_atop_o   (                                                                     ),  // Not used
    .mem_we_o     (hw_id_mem_we                                                         ),
    .mem_rvalid_i (hw_id_mem_req_q                                                      ),
    .mem_rdata_i  (hw_id_mem_rdata                                                      )
  );

  always_ff @(posedge u_top_chip_system.clkmgr_clocks.clk_main_infra
              or negedge u_top_chip_system.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]) begin
    if (!u_top_chip_system.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]) begin
      hw_id_mem_req_q <= 1'b0;
      hw_id_sel_q     <= 1'b0;
    end else begin
      hw_id_mem_req_q <= hw_id_mem_req;
      hw_id_sel_q     <= hw_id_mem_req && !hw_id_mem_we && (hw_id_mem_addr[7:0] == 8'h00);
    end
  end

  assign hw_id_mem_rdata = hw_id_sel_q ? {top_pkg::HwIdFpgaGenesys2, {(top_pkg::AxiDataWidth-32){1'b0}}} : '0;

endmodule
