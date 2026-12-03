// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

module top_chip_verilator (
  input logic clk_i,
  input logic rst_ni
);

  // Special addresses for SW-DV communication, shared with the UVM testbench via sw_dv_pkg
  import sw_dv_pkg::SW_DV_START_ADDR;
  import sw_dv_pkg::SW_DV_SIZE;
  import sw_dv_pkg::SW_DV_TEST_STATUS_ADDR;
  import sw_dv_pkg::SW_DV_HW_ID_ADDR;
  import sw_dv_pkg::SW_DV_LOG_ADDR;

  // GPIO signals
  logic [31:0] gpio_inputs;
  logic [31:0] gpio_outputs;
  logic [31:0] gpio_en_outputs;

  // I^2C signals
  // Output and output enable clock and data from system.
  logic i2c_scl_sys_o, i2c_scl_sys_oe;
  logic i2c_sda_sys_o, i2c_sda_sys_oe;
  // Output clock and data to the I^2C bus.
  wire i2c_scl_sys_out = i2c_scl_sys_oe ? i2c_scl_sys_o : 1'b1;
  wire i2c_sda_sys_out = i2c_sda_sys_oe ? i2c_sda_sys_o : 1'b1;
  // Clock and data from the I2C DPI model.
  wire i2c_scl_dpi, i2c_sda_dpi;
  // Input clock and data from the I^2C bus; these signals must reflect the physical I^2C bus,
  // ie. they carry both the outbound and the inbound activity, because otherwise the controller
  // will perceive a mismatch between its own transmissions and the inputs as bus contention.
  wire i2c_scl_sys_in = i2c_scl_sys_out & i2c_scl_dpi;
  wire i2c_sda_sys_in = i2c_sda_sys_out & i2c_sda_dpi;

  // UART signals
  logic uart_rx;
  logic uart_tx;

  // SPI device signals
  logic       spi_device_sck;
  logic       spi_device_csb;
  logic [3:0] qspi_device_sdo;
  logic [3:0] qspi_device_sdo_en;
  logic       spi_device_sdi;

  // SPI host signals
  logic       spi_host_sck,    spi_host_csb;
  logic       spi_host_sck_en, spi_host_csb_en;
  logic       spi_host_input;
  logic [3:0] spi_host_sd_output;
  logic [3:0] spi_host_sd_en_output;
  logic       microsd_det;

  // Noise source signals
  logic                                      rng_enable;
  logic                                      rng_valid;
  logic [top_pkg::EntropySrcRngBusWidth-1:0] rng_bits;

  // AXI signals
  top_pkg::axi_dram_req_t  dram_req;
  top_pkg::axi_dram_resp_t dram_resp;

  // JTAG signals
  logic jtag_tck;
  logic jtag_tms;
  logic jtag_tdi;
  logic jtag_tdo;
  logic jtag_trst_n;

  // CHERI Mocha top
  top_chip_system #(
    .SramInitFile(""),
    .RomInitFile ("")
  ) u_top_chip_system (
    .clk_i,
    .rst_ni,

    .gpio_i    ({microsd_det, gpio_inputs[30:0]}),
    .gpio_o    (gpio_outputs),
    .gpio_en_o (gpio_en_outputs),

    .uart_rx_i (uart_rx),
    .uart_tx_o (uart_tx),

    .axi_mailbox_req_i   ('0),
    .axi_mailbox_resp_o  ( ),
    .mailbox_ext_irq_o   ( ),

    .i2c_scl_i    (i2c_scl_sys_in),
    .i2c_scl_o    (i2c_scl_sys_o),
    .i2c_scl_en_o (i2c_scl_sys_oe),
    .i2c_sda_i    (i2c_sda_sys_in),
    .i2c_sda_o    (i2c_sda_sys_o),
    .i2c_sda_en_o (i2c_sda_sys_oe),

    .spi_device_sck_i     (spi_device_sck),
    .spi_device_csb_i     (spi_device_csb),
    .spi_device_sd_o      (qspi_device_sdo),
    .spi_device_sd_en_o   (qspi_device_sdo_en),
    .spi_device_sd_i      ({3'h0, spi_device_sdi}), // SPI MOSI = QSPI DQ0
    .spi_device_tpm_csb_i ('0),

    .spi_host_sck_o    (spi_host_sck),
    .spi_host_sck_en_o (spi_host_sck_en),
    .spi_host_csb_o    (spi_host_csb),
    .spi_host_csb_en_o (spi_host_csb_en),
    .spi_host_sd_o     (spi_host_sd_output),
    .spi_host_sd_en_o  (spi_host_sd_en_output),
    // Legacy SPI present in SD cards does not allow bi-directional wires.
    // They only work in standard mode, where sd_o[0]=COPI and sd_i[1]=CIPO.
    .spi_host_sd_i     ({2'b0, spi_host_input, 1'b0}), // SPI CIPO = QSPI DQ1

    .entropy_src_rng_enable_o (rng_enable),
    .entropy_src_rng_valid_i  (rng_valid),
    .entropy_src_rng_bits_i   (rng_bits),

    .dram_req_o  (dram_req),
    .dram_resp_i (dram_resp),

    .sw_dv_req_o  (sw_dv_req),
    .sw_dv_resp_i (sw_dv_resp),

    .rest_of_chip_req_o  ( ), // Rest of chip AXI tie-off
    .rest_of_chip_resp_i ('0),

    .ethernet_irq_i ('0), // Ethernet interrupt in tie-off.

    .dm_jtag_tck    (jtag_tck),
    .dm_jtag_tms    (jtag_tms),
    .dm_jtag_tdi    (jtag_tdi),
    .dm_jtag_tdo    (jtag_tdo),
    .dm_jtag_trst_n (jtag_trst_n),

    .debug_en_i (1'b1)
  );

  // No support for dual or quad SPI in loopback mode right now.
  logic unused_spi_host = |{spi_host_sd_output[3:1], spi_host_sd_en_output[3:1]};

  // Virtual GPIO
  gpiodpi #(
    .N_GPIO(32)
  ) u_gpiodpi (
    .clk_i,
    .rst_ni,
    .active        (1'b1),
    .gpio_p2d      (gpio_inputs),
    .gpio_d2p      (gpio_outputs),
    .gpio_en_d2p   (gpio_en_outputs),
    .gpio_pull_en  (32'hFFFF_FFFF), // pull-ups for all GPIOs
    .gpio_pull_sel (32'hFFFF_FFFF)  // pull-ups for all GPIOs
  );

  // I2C DPI - model an AS621x temperature sensor
  i2cdpi #(
    .ID ("i2c1")  // "i2c1" selects AS621x model
  ) u_i2cdpi (
    // Use clock-synchronised reset to avoid observing false-high signals near the start of time
    .rst_ni  (u_top_chip_system.u_i2c.rst_ni),
    // The connected signal names are from the perspective of the controller.
    .scl_i   (i2c_scl_sys_out),
    .sda_i   (i2c_sda_sys_out),
    .scl_o   (i2c_scl_dpi),
    .sda_o   (i2c_sda_dpi),
    // Out-Of-Band data.
    .oob_in  ('0),
    .oob_out ( )  // not used
  );

  // Virtual UART
  uartdpi #(
    .BAUD        ( 1_000_000                                                   ),
    .FREQ        ( 50_000_000                                                ),
    .EXIT_STRING ( "Safe to exit simulator.\xd8\xaf\xfb\xa0\xc7\xe1\xa9\xd7" )
  ) u_uartdpi (
    .clk_i,
    .rst_ni,
    .active(1'b1),
    .tx_o  (uart_rx),
    .rx_i  (uart_tx)
  );

  // Virtual jtag
  jtagdpi #(
    .Name       ( "jtag0" ),
    .ListenPort ( 44853   )
  ) u_jtagdpi (
    .clk_i,
    .rst_ni,
    .active      (1'b1),
    .jtag_tck    (jtag_tck),
    .jtag_tms    (jtag_tms),
    .jtag_tdi    (jtag_tdi),
    .jtag_tdo    (jtag_tdo),
    .jtag_trst_n (jtag_trst_n),
    .jtag_srst_n ( )
  );

  // Virtual SPI host
  spidpi u_spidpi (
    .clk_i,
    .rst_ni,
    .spi_device_sck_o   (spi_device_sck),
    .spi_device_csb_o   (spi_device_csb),
    .spi_device_sdi_o   (spi_device_sdi),
    .spi_device_sdo_i   (qspi_device_sdo[1]),   // SPI CIPO = QSPI DQ1
    .spi_device_sdo_en_i(qspi_device_sdo_en[1]) // SPI CIPO = QSPI DQ1
  );

  // Virtual SPI Device - model an SD card (in a limited way)
  spidevicedpi #(
    .ID       ("microsd"),
    .NDevices (1),
    .DataW    (1),
    .OOB_InW  (1),
    .OOB_OutW (1)
  ) u_spidevicedpi_microsd (
    .rst_ni,
    .sck    (spi_host_sck_en ? spi_host_sck : 1'b0),
    .cs     (spi_host_csb_en ? spi_host_csb : 1'b0),
    .copi   (spi_host_sd_en_output[0] ? spi_host_sd_output[0] : 1'b0), // SPI COPI = QSPI DQ0
    .cipo   (spi_host_input),
    .oob_in ( ), // not used
    .oob_out(microsd_det)
  );

  `define DUT               u_top_chip_system
  `define SIM_SRAM_IF       u_sim_sram.u_sim_sram_if

  // SW-DV window AXI signals: routed directly from the main crossbar via the dedicated port.
  top_pkg::axi_dev_req_t  sw_dv_req;
  top_pkg::axi_dev_resp_t sw_dv_resp;

  // SW-DV sink: receives only SW-DV window traffic from the crossbar.
  sim_sram_axi_sink u_sim_sram (
    .clk_i      (`DUT.clkmgr_clocks.clk_main_infra                       ),
    .rst_ni     (`DUT.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]),
    .axi_req_i  (sw_dv_req                                               ),
    .axi_resp_o (sw_dv_resp                                              )
  );

  // Instantiate the SW test status interface & connect signals from sim_sram_if instance
  // instantiated inside sim_sram. Bind would have worked nicely here, but Verilator segfaults
  // when trace is enabled (#3951).
  sw_test_status_if u_sw_test_status_if (
    .clk_i    (`SIM_SRAM_IF.clk_i            ),
    .rst_ni   (`SIM_SRAM_IF.rst_ni           ),
    .fetch_en (1'b0                          ),
    .wr_valid (`SIM_SRAM_IF.wr_valid         ),
    .addr     (`SIM_SRAM_IF.wr_addr[31:0]    ), // Only lower 32-bits is enough
    .data     (`SIM_SRAM_IF.wr_data[15:0]    )  // Test status is 16-bits wide
  );

  // SW log monitor, the counterpart of the sw_logger_if bind in the UVM testbench
  sw_dv_log_dpi #(
    .SwLogAddr (SW_DV_LOG_ADDR)
  ) u_sw_dv_log_dpi (
    .clk_i    (`SIM_SRAM_IF.clk_i            ),
    .rst_ni   (`SIM_SRAM_IF.rst_ni           ),
    .wr_valid (`SIM_SRAM_IF.wr_valid         ),
    .addr     (`SIM_SRAM_IF.wr_addr[31:0]    ), // Only lower 32-bits is enough
    .data     (`SIM_SRAM_IF.wr_data[31:0]    )  // Log data is 32-bits wide
  );

  // Set special SW-DV registers
  initial begin
    `SIM_SRAM_IF.start_addr                 = SW_DV_START_ADDR;
    `SIM_SRAM_IF.sw_dv_size                 = SW_DV_SIZE;
    `SIM_SRAM_IF.hw_id_addr                 = SW_DV_HW_ID_ADDR;
    `SIM_SRAM_IF.hw_id                      = top_pkg::HwIdSimVerilator;
    u_sw_test_status_if.sw_test_status_addr = SW_DV_TEST_STATUS_ADDR;
  end

  // A failing verdict never reaches this block: sw_test_status_if reports it with $error, which
  // becomes a $stop, aborting the run with a non-zero exit status. So this only ever runs on the
  // passing path, and $finish is enough to leave the exit status at 0.
  always @(posedge `SIM_SRAM_IF.clk_i) begin
    if (u_sw_test_status_if.sw_test_done) begin
      $display("Verilator sim termination requested");
      $display("Your simulation wrote to 0x%h", u_sw_test_status_if.sw_test_status_addr);
      dv_test_status_pkg::dv_test_status(u_sw_test_status_if.sw_test_passed);
      $finish;
    end
  end

  `undef DUT
  `undef SIM_SRAM_IF

  // Mock AXI external memory
  sim_dram_wrapper u_dram_wrapper(
    .clk_i  (u_top_chip_system.clkmgr_clocks.clk_main_infra),
    .rst_ni (u_top_chip_system.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]),

    // AXI interface
    .axi_req_i  (dram_req),
    .axi_resp_o (dram_resp)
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
endmodule
