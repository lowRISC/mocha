// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

module tb;
  // Dependency packages
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import top_pkg::*;
  import mem_bkdr_util_pkg::mem_bkdr_util;
  import rom_ctrl_bkdr_util_pkg::rom_ctrl_bkdr_util;
  import top_chip_dv_env_pkg::*;
  import top_chip_dv_test_pkg::*;
  import gpio_env_pkg::NUM_GPIOS;
  import prim_mubi_pkg::MuBi4False;

  import top_chip_dv_env_pkg::SW_DV_START_ADDR;
  import top_chip_dv_env_pkg::SW_DV_TEST_STATUS_ADDR;
  import top_chip_dv_env_pkg::SW_DV_LOG_ADDR;
  import top_chip_dv_env_pkg::SW_DV_HW_ID_ADDR;
  import top_chip_dv_env_pkg::SW_DV_HW_ID;

  // Macro includes
  `include "uvm_macros.svh"
  `include "dv_macros.svh"
  `include "chip_hier_macros.svh"

  // ------ Signals ------
  wire clk;
  wire rst_n;

  // GPIO connections
  wire  [NUM_GPIOS-1:0] gpio_pads;    // A wire connected to bidirectional pads in pins_if
  logic [NUM_GPIOS-1:0] dut_gpio_o;
  logic [NUM_GPIOS-1:0] dut_gpio_en_o;

  // SPI host connections, observed and answered by the SPI device agent through spi_device_if
  wire  [3:0] spi_host_sio;     // A wire connected to bidirectional data lines in spi_if
  logic [3:0] spi_host_sd;
  logic [3:0] spi_host_sd_en;
  logic       spi_host_sck;
  logic       spi_host_sck_en;
  logic       spi_host_csb;
  logic       spi_host_csb_en;

  // SPI device connections. The chip selects come from the SPI host agent: bit 0 selects the flash
  // interface and bit 1 the TPM interface.
  wire  [3:0] spi_device_sio;   // A wire connected to bidirectional data lines in spi_if
  logic [3:0] spi_device_sd;
  logic [3:0] spi_device_sd_en;
  wire  [1:0] spi_device_csb;

  // Noise source connections
  logic                                      rng_enable;
  logic                                      rng_valid;
  logic [top_pkg::EntropySrcRngBusWidth-1:0] rng_bits;

  // I2C connections
  wire  scl;
  wire  sda;
  logic scl_en_o;
  logic sda_en_o;
  logic scl_o;
  logic sda_o;

  // Power good indication
  wire  power_main_ok_pad;  // A wire connected to bidirectional pads in pins_if

  // Key connections
  // A wire connected to bidirectional pads in pins_if
  wire  [top_port_interface_pkg::KeyWidth-1:0] key_pads;

  // Rollback counter connections
  // A wire connected to bidirectional pads in pins_if
  wire  [top_port_interface_pkg::RollbackCounterWidth-1:0] rollback_counter_pads;

  // ------ Interfaces ------
  clk_rst_if sys_clk_if(.clk(clk), .rst_n(rst_n));
  uart_if uart_if();
  pins_if #(NUM_GPIOS) gpio_pins_if (.pins(gpio_pads));
  pins_if #(1) power_main_pins_if (.pins(power_main_ok_pad));
  pins_if #(top_port_interface_pkg::KeyWidth) key_pins_if (.pins(key_pads));
  pins_if #(top_port_interface_pkg::RollbackCounterWidth) rollback_counter_pins_if (
    .pins(rollback_counter_pads)
  );
  i2c_if i2c_if (.clk_i(clk    ),
                 .rst_ni(rst_n ),
                 .scl_io(scl   ),
                 .sda_io(sda   )
                );
  spi_if spi_host_if (.rst_n(dut.rstmgr_resets.rst_spi_device_n[rstmgr_pkg::DomainMainSel]),
                      .sio  (spi_device_sio));
  spi_if spi_device_if (.rst_n(dut.rstmgr_resets.rst_spi_host_n[rstmgr_pkg::DomainMainSel]),
                        .sio  (spi_host_sio));
  rom_check_if u_rom_check_if (.pwrmgr_data_i(`SYSTEM_HIER.rom_ctrl_pwrmgr_data),
                               .fetch_en_i   (`SYSTEM_HIER.pwrmgr_fetch_en));

  // Passive AXI monitors on each AXI itf of the crossbar
  wire axi_mon_rst_n = dut.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel];

  // ---- Host (manager) ports ----
  `define AXI_MON_MGR(u_inst, host, agent_name)                     \
    axi_vip_if #(                                                   \
      .req_t     (top_pkg::axi_req_t),                              \
      .resp_t    (top_pkg::axi_resp_t),                             \
      .IdWidth   (top_pkg::AxiIdWidth),                             \
      .AddrWidth (top_pkg::AxiAddrWidth),                           \
      .DataWidth (top_pkg::AxiDataWidth),                           \
      .UserWidth (top_pkg::AxiUserWidth),                           \
      .IfMode    (axi_agent_pkg::Monitor),                          \
      .CfgScope  ({"*.", agent_name})                               \
    ) u_inst (.clk_i(dut.clkmgr_clocks.clk_main_infra),              \
             .rst_ni(axi_mon_rst_n));                            \
    assign u_inst.axi_req  = `AXI_XBAR_HIER.slv_ports_req_i [host]; \
    assign u_inst.axi_resp = `AXI_XBAR_HIER.slv_ports_resp_o[host]

  // ---- Device (subordinate) ports ----
  `define AXI_MON_SUB(u_inst, dev, agent_name)                      \
    axi_vip_if #(                                                   \
      .req_t     (top_pkg::axi_dev_req_t),                          \
      .resp_t    (top_pkg::axi_dev_resp_t),                         \
      .IdWidth   (top_pkg::AxiDevIdWidth),                          \
      .AddrWidth (top_pkg::AxiAddrWidth),                           \
      .DataWidth (top_pkg::AxiDataWidth),                           \
      .UserWidth (top_pkg::AxiUserWidth),                           \
      .IfMode    (axi_agent_pkg::Monitor),                          \
      .CfgScope  ({"*.", agent_name})                               \
    ) u_inst (.clk_i(dut.clkmgr_clocks.clk_main_infra),              \
             .rst_ni(axi_mon_rst_n));                            \
    assign u_inst.axi_req  = `AXI_XBAR_HIER.mst_ports_req_o [dev];  \
    assign u_inst.axi_resp = `AXI_XBAR_HIER.mst_ports_resp_i[dev]

  `AXI_MON_MGR(u_axi_mon_cva6,               top_pkg::CVA6,             "m_mgr_axi_CVA6");
  `AXI_MON_MGR(u_axi_mon_dm_host,            top_pkg::DM_HOST,          "m_mgr_axi_DM_HOST");
  `AXI_MON_SUB(u_axi_mon_romctrlmem,         top_pkg::RomCtrlMem,       "m_sub_axi_RomCtrlMem");
  `AXI_MON_SUB(u_axi_mon_sram,               top_pkg::SRAM,             "m_sub_axi_SRAM");
  `AXI_MON_SUB(u_axi_mon_dm_dev,             top_pkg::DM_DEV,           "m_sub_axi_DM_DEV");
  `AXI_MON_SUB(u_axi_mon_mailbox,            top_pkg::Mailbox,          "m_sub_axi_Mailbox");
  `AXI_MON_SUB(u_axi_mon_top_port_interface, top_pkg::TopPortInterface, "m_sub_axi_TopPortInterface");
  `AXI_MON_SUB(u_axi_mon_restofchip,         top_pkg::RestOfChip,       "m_sub_axi_RestOfChip");
  `AXI_MON_SUB(u_axi_mon_tlcrossbar,         top_pkg::TlCrossbar,       "m_sub_axi_TlCrossbar");
  `AXI_MON_SUB(u_axi_mon_dram,               top_pkg::DRAM,             "m_sub_axi_DRAM");
  // No agent takes this tap, so only the AXI protocol assertions use it
  `AXI_MON_SUB(u_axi_mon_swdvwindow,         top_pkg::SwDvWindow,       "m_sub_axi_SwDvWindow");

  `undef AXI_MON_MGR
  `undef AXI_MON_SUB

  // ------ Mock DRAM ------
  top_pkg::axi_dram_req_t  dram_req;
  top_pkg::axi_dram_resp_t dram_resp;

  // ------ SW-DV window ------
  top_pkg::axi_dev_req_t  sw_dv_req;
  top_pkg::axi_dev_resp_t sw_dv_resp;

  // ------ Rest of chip ------
  top_pkg::axi_dev_req_t  rest_of_chip_req;
  top_pkg::axi_dev_resp_t rest_of_chip_resp;

  sim_dram_wrapper u_dram_wrapper (
    // Clock and reset.
    .clk_i      (dut.clkmgr_clocks.clk_main_infra),
    .rst_ni     (dut.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]),
    // AXI interface.
    .axi_req_i  (dram_req                        ),
    .axi_resp_o (dram_resp                       )
  );

  // ------ External mailbox port ------
  // An AXI manager agent drives the port in place of the rest of the SoC, on the clock and reset
  // of the mailbox behind it
  axi_vip_if #(
    .req_t     (top_pkg::axi_req_t             ),
    .resp_t    (top_pkg::axi_resp_t            ),
    .IdWidth   (top_pkg::AxiIdWidth            ),
    .AddrWidth (top_pkg::AxiAddrWidth          ),
    .DataWidth (top_pkg::AxiDataWidth          ),
    .UserWidth (top_pkg::AxiUserWidth          ),
    .IfMode    (axi_agent_pkg::Manager         ),
    .CfgScope  ("*.env.m_mailbox_ext_axi_agent")
  ) u_mailbox_ext_axi_if (
    .clk_i  (dut.clkmgr_clocks.clk_main_infra                       ),
    .rst_ni (dut.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel])
  );

  top_pkg::axi_req_t  mailbox_ext_req;
  top_pkg::axi_resp_t mailbox_ext_resp;
  assign mailbox_ext_req               = u_mailbox_ext_axi_if.axi_req;
  assign u_mailbox_ext_axi_if.axi_resp = mailbox_ext_resp;

  wire mailbox_ext_irq;
  pins_if #(1) mailbox_ext_irq_if (.pins(mailbox_ext_irq));

  // ------ Debug module ------
  jtag_if dm_jtag_if();

  // debug_en_i, which the environment drives while the chip is held in reset
  wire debug_en;
  pins_if #(1) debug_en_if (.pins(debug_en));

  // ------ Noise source ------
  rng u_rng(
    .clk_i  (dut.clkmgr_clocks.clk_io_infra),
    .rst_ni (dut.rstmgr_resets.rst_io_n[rstmgr_pkg::DomainMainSel]),

    // Entropy output bus
    .rng_enable_i (rng_enable),
    .rng_valid_o  (rng_valid),
    .rng_bits_o   (rng_bits)
  );

  // ------ DUT ------
  top_chip_system #(
    .SramInitFile(""),
    .RomInitFile ("")
  ) dut (
    // Clock and reset.
    .clk_i                (clk                  ),
    .rst_ni               (rst_n                ),
    // Main power good indication.
    .power_main_ok_i      (power_main_ok_pad    ),
    // GPIO inputs and outputs with output enable
    .gpio_i               (gpio_pads            ),
    .gpio_o               (dut_gpio_o           ),
    .gpio_en_o            (dut_gpio_en_o        ),
    // UART receive and transmit.
    .uart_rx_i            (uart_if.uart_rx      ),
    .uart_tx_o            (uart_if.uart_tx      ),
    // I2C controller/target bidirectional interface.
    .i2c_scl_i            (scl                  ),
    .i2c_scl_o            (scl_o                ),
    .i2c_scl_en_o         (scl_en_o             ),
    .i2c_sda_i            (sda                  ),
    .i2c_sda_o            (sda_o                ),
    .i2c_sda_en_o         (sda_en_o             ),
    // External Mailbox port
    .axi_mailbox_req_i    (mailbox_ext_req      ),
    .axi_mailbox_resp_o   (mailbox_ext_resp     ),
    .mailbox_ext_irq_o    (mailbox_ext_irq      ),
    // SPI device receive and transmit.
    .spi_device_sck_i     (spi_host_if.sck      ),
    .spi_device_csb_i     (spi_device_csb[0]    ),
    .spi_device_sd_o      (spi_device_sd        ),
    .spi_device_sd_en_o   (spi_device_sd_en     ),
    .spi_device_sd_i      (spi_device_sio       ),
    .spi_device_tpm_csb_i (spi_device_csb[1]    ),
    // SPI host.
    .spi_host_sck_o       (spi_host_sck         ),
    .spi_host_sck_en_o    (spi_host_sck_en      ),
    .spi_host_csb_o       (spi_host_csb         ),
    .spi_host_csb_en_o    (spi_host_csb_en      ),
    .spi_host_sd_o        (spi_host_sd          ),
    .spi_host_sd_en_o     (spi_host_sd_en       ),
    .spi_host_sd_i        (spi_host_sio         ),
    // Entropy source.
    .entropy_src_rng_enable_o (rng_enable       ),
    .entropy_src_rng_valid_i  (rng_valid        ),
    .entropy_src_rng_bits_i   (rng_bits         ),
    // DRAM.
    .dram_req_o           (dram_req             ),
    .dram_resp_i          (dram_resp            ),
    // SW-DV window AXI.
    .sw_dv_req_o          (sw_dv_req            ),
    .sw_dv_resp_i         (sw_dv_resp           ),
    // Rest of chip AXI.
    .rest_of_chip_req_o   (rest_of_chip_req     ),
    .rest_of_chip_resp_i  (rest_of_chip_resp    ),
    // Ethernet interrupt in tie-off.
    .ethernet_irq_i       ('0                   ),
    // Debug module JTAG.
    .dm_jtag_tck          (dm_jtag_if.tck       ),
    .dm_jtag_tms          (dm_jtag_if.tms       ),
    .dm_jtag_tdi          (dm_jtag_if.tdi       ),
    .dm_jtag_tdo          (dm_jtag_if.tdo       ),
    .dm_jtag_trst_n       (dm_jtag_if.trst_n    ),
    // Testing control.
    .debug_en_i           (debug_en             ),
    // Manual DFT signals.
    .scan_clk_i           (1'b0                 ),
    .scan_rst_ni          (1'b1                 ),
    .scanmode_i           (MuBi4False           ),
    .mbist_en_i           (1'b0                 ),
    // Exposed encryption key.
    .key_o                (key_pads             ),
    // Rollback counter value.
    .rollback_counter_i   (rollback_counter_pads),
    // RAM/ROM config tie-offs
    .cva6_icache_tag_cut_ram_cfg_i      ('{default: '{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}}),
    .cva6_icache_tag_cut_ram_cfg_rsp_o  (                                                           ),
    .cva6_icache_data_cut_ram_cfg_i     ('{default: '{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}}),
    .cva6_icache_data_cut_ram_cfg_rsp_o (                                                           ),
    .cva6_dcache_dir_ram_cfg_i          ('{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}            ),
    .cva6_dcache_dir_ram_cfg_rsp_o      (                                                           ),
    .cva6_dcache_dir_user_ram_cfg_i     ('{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}            ),
    .cva6_dcache_dir_user_ram_cfg_rsp_o (                                                           ),
    .cva6_dcache_data_ram_cfg_i         ('{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}            ),
    .cva6_dcache_data_ram_cfg_rsp_o     (                                                           ),
    .tagctrl_root_dir_ram_cfg_i         ('{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}            ),
    .tagctrl_root_dir_ram_cfg_rsp_o     (                                                           ),
    .tagctrl_root_data_ram_cfg_i        ('{default: '{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}}),
    .tagctrl_root_data_ram_cfg_rsp_o    (                                                           ),
    .tagctrl_leaf_dir_ram_cfg_i         ('{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}            ),
    .tagctrl_leaf_dir_ram_cfg_rsp_o     (                                                           ),
    .tagctrl_leaf_data_ram_cfg_i        ('{default: '{default: prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT}}),
    .tagctrl_leaf_data_ram_cfg_rsp_o    (                                                           ),
    .sram_tag_ram_cfg_i                 (prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT                        ),
    .sram_tag_ram_cfg_rsp_o             (                                                           ),
    .sram_data_ram_cfg_i                (prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT                        ),
    .sram_data_ram_cfg_rsp_o            (                                                           ),
    .i2c_ram_cfg_i                      (prim_ram_1p_pkg::RAM_1P_CFG_DEFAULT                        ),
    .i2c_ram_cfg_rsp_o                  (                                                           ),
    .spi_device_sys2spi_ram_cfg_i       (prim_ram_2p_pkg::RAM_2P_CFG_DEFAULT                        ),
    .spi_device_sys2spi_ram_cfg_rsp_o   (                                                           ),
    .spi_device_spi2sys_ram_cfg_i       (prim_ram_2p_pkg::RAM_2P_CFG_DEFAULT                        ),
    .spi_device_spi2sys_ram_cfg_rsp_o   (                                                           ),
    .rom_cfg_i                          (prim_rom_pkg::ROM_CFG_DEFAULT                              )
  );

  // Assignment to the GPIO pads. If dut_gpio_en_o[i] is disabled, then let the gpio_pad[i] float so
  // an external device / driver can drive it.
  for (genvar i = 0; i < NUM_GPIOS; i++) begin : gen_gpio_pads
    assign gpio_pads[i] = dut_gpio_en_o[i] ? dut_gpio_o[i] : 1'bz;
  end

  // The DUT drives each SPI device data line while it enables it, and the SPI host agent otherwise
  for (genvar i = 0; i < 4; i++) begin : gen_spi_device_sio
    assign spi_device_sio[i] = spi_device_sd_en[i] ? spi_device_sd[i] : 1'bz;
  end
  assign spi_device_csb = spi_host_if.csb;

  // The DUT drives each SPI host data line while it enables it, and the SPI device agent otherwise.
  // SCK and the chip select fall back to their idle levels while the DUT does not drive them, and
  // the unused second chip select of the agent stays inactive.
  for (genvar i = 0; i < 4; i++) begin : gen_spi_host_sio
    assign spi_host_sio[i] = spi_host_sd_en[i] ? spi_host_sd[i] : 1'bz;
  end
  assign spi_device_if.sck = spi_host_sck_en ? spi_host_sck : 1'b0;
  assign spi_device_if.csb = {1'b1, spi_host_csb_en ? spi_host_csb : 1'b1};

  // Modelling the open-drain circuit
  assign (strong0, weak1) scl = (scl_en_o) ? scl_o : 1'b1;
  assign (strong0, weak1) sda = (sda_en_o) ? sda_o : 1'b1;

  // SW-DV sink: receives only SW-DV window traffic from the crossbar.
  sim_sram_axi_sink u_sim_sram (
    .clk_i      (dut.clkmgr_clocks.clk_main_infra                       ),
    .rst_ni     (dut.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel]),
    .axi_req_i  (sw_dv_req                                              ),
    .axi_resp_o (sw_dv_resp                                             )
  );

  // Rest of chip: an AXI subordinate agent with a memory answers the port in place of the rest of
  // the SoC, on the clock and reset of the crossbar behind it
  axi_vip_if #(
    .req_t     (top_pkg::axi_dev_req_t           ),
    .resp_t    (top_pkg::axi_dev_resp_t          ),
    .IdWidth   (top_pkg::AxiDevIdWidth           ),
    .AddrWidth (top_pkg::AxiAddrWidth            ),
    .DataWidth (top_pkg::AxiDataWidth            ),
    .UserWidth (top_pkg::AxiUserWidth            ),
    .IfMode    (axi_agent_pkg::Subordinate       ),
    .CfgScope  ("*.env.m_rest_of_chip_axi_agent")
  ) u_rest_of_chip_axi_if (
    .clk_i  (dut.clkmgr_clocks.clk_main_infra                       ),
    .rst_ni (dut.rstmgr_resets.rst_main_n[rstmgr_pkg::DomainMainSel])
  );

  assign u_rest_of_chip_axi_if.axi_req = rest_of_chip_req;
  assign rest_of_chip_resp             = u_rest_of_chip_axi_if.axi_resp;

  // ------ Memory backdoor accesses ------
  if (prim_pkg::PrimTechName == "Generic") begin : gen_mem_bkdr_utils
    initial begin
      chip_mem_e         mem;
      mem_bkdr_util      m_mem_bkdr_util[chip_mem_e];
      rom_ctrl_bkdr_util rom_bkdr_util;

      m_mem_bkdr_util[ChipMemSRAM] = new(
        .name                 ("mem_bkdr_util[ChipMemSRAM]"       ),
        .path                 (`DV_STRINGIFY(`SRAM_MEM_HIER)      ),
        .depth                ($size(`SRAM_MEM_HIER)              ),
        .n_bits               ($bits(`SRAM_MEM_HIER)              ),
        .err_detection_scheme (mem_bkdr_util_pkg::ErrDetectionNone),
        .system_base_addr     (top_pkg::SRAMBase                  )
      );

      // Zero-initialise SRAM to prevent X-propagation through its AXI path.
      m_mem_bkdr_util[ChipMemSRAM].clear_mem();
      `MEM_BKDR_UTIL_FILE_OP(m_mem_bkdr_util[ChipMemSRAM], `SRAM_MEM_HIER)

      // rom_ctrl_bkdr_util can also access a word by its logical address, through the address and
      // data scrambling that rom_ctrl applies with this key and nonce. It is built in its own
      // variable because constructing straight into m_mem_bkdr_util would build the base class.
      rom_bkdr_util = new(
        .name                 ("mem_bkdr_util[ChipMemROM]"        ),
        .path                 (`DV_STRINGIFY(`ROM_MEM_HIER)       ),
        .depth                ($size(`ROM_MEM_HIER)               ),
        .n_bits               ($bits(`ROM_MEM_HIER)               ),
        .err_detection_scheme (mem_bkdr_util_pkg::ErrDetectionNone),
        .key                  (top_pkg::RndCnstRomCtrlScrKey      ),
        .nonce                (top_pkg::RndCnstRomCtrlScrNonce    ),
        .system_base_addr     (top_pkg::RomCtrlMemBase            )
      );
      m_mem_bkdr_util[ChipMemROM] = rom_bkdr_util;

      `MEM_BKDR_UTIL_FILE_OP(m_mem_bkdr_util[ChipMemROM], `ROM_MEM_HIER)

      // Zero-init DRAM with a direct SV loop (not clear_mem) before loading the vmem: prim_ram_1p
      // starts as X, and reads outside the binary range propagate into tag-controller FIFOs (DataKnown_A).
      for (int unsigned dram_init_i = 0; dram_init_i < $size(`DRAM_MEM_HIER); dram_init_i++) begin
        `DRAM_MEM_HIER[dram_init_i] = '0;
      end

      m_mem_bkdr_util[ChipMemDRAM] = new(
        .name                 ("mem_bkdr_util[ChipMemDRAM]"       ),
        .path                 (`DV_STRINGIFY(`DRAM_MEM_HIER)      ),
        .depth                ($size(`DRAM_MEM_HIER)              ),
        .n_bits               (longint'($size(`DRAM_MEM_HIER))*$bits(`DRAM_MEM_HIER[0])),
        .err_detection_scheme (mem_bkdr_util_pkg::ErrDetectionNone),
        .system_base_addr     (top_pkg::DRAMBase                  )
      );

      `MEM_BKDR_UTIL_FILE_OP(m_mem_bkdr_util[ChipMemDRAM], `DRAM_MEM_HIER)

      mem = mem.first();
      do begin
        uvm_config_db#(mem_bkdr_util)::set(
            null, "*.env", m_mem_bkdr_util[mem].get_name(), m_mem_bkdr_util[mem]);
        mem = mem.next();
      end while (mem != mem.first());
    end
  end : gen_mem_bkdr_utils

  // Bind the SW test status interface directly to the sim SRAM interface.
  bind `SIM_SRAM_IF sw_test_status_if u_sw_test_status_if (
    .addr     (wr_addr[31:0]),  // Only lower 32-bits is enough (see AddrUpperBitsZero_A)
    .data     (wr_data[15:0]),  // Test status is 16-bits wide
    .fetch_en (1'b0), // use constant, as there is no pwrmgr-provided CPU fetch enable signal
    .*
  );

  // Bind the SW logger interface directly to the sim SRAM interface.
  bind `SIM_SRAM_IF sw_logger_if u_sw_logger_if (
    .addr (wr_addr[31:0]), // Only lower 32-bits is enough (see AddrUpperBitsZero_A)
    .data (wr_data[31:0]), // Log data is 32-bits wide (see DataUpperBitsZero_A)
    .*
  );

  // Check that signals going into sw_test_status_if and sw_logger_if are always less 32-bits wide
  `ASSERT(AddrUpperBitsZero_A,
    `SIM_SRAM_IF.req.aw_valid |-> (`SIM_SRAM_IF.req.aw.addr[top_pkg::AxiAddrWidth-1:32] == 0),
    `SIM_SRAM_IF.clk_i, !`SIM_SRAM_IF.rst_ni)

  `ASSERT(DataUpperBitsZero_A,
    `SIM_SRAM_IF.req.w_valid |-> (`SIM_SRAM_IF.req.w.strb[top_pkg::AxiStrbWidth-1:4] == 0),
    `SIM_SRAM_IF.clk_i, !`SIM_SRAM_IF.rst_ni)

  `ASSERT_INIT(AddrSwDv_A, $size(SW_DV_START_ADDR) == 32)

  // ------ Initialisation ------
  initial begin
    // Set base of SW DV special write locations
    `SIM_SRAM_IF.start_addr                              = SW_DV_START_ADDR;
    `SIM_SRAM_IF.sw_dv_size                              = SW_DV_SIZE;
    `SIM_SRAM_IF.hw_id                                   = SW_DV_HW_ID;
    `SIM_SRAM_IF.hw_id_addr                              = SW_DV_HW_ID_ADDR;
    `SIM_SRAM_IF.u_sw_test_status_if.sw_test_status_addr = SW_DV_TEST_STATUS_ADDR;
    `SIM_SRAM_IF.u_sw_logger_if.sw_log_addr              = SW_DV_LOG_ADDR;

    // Enable GPIO pull-ups to support the SW boot process. While only pin 8 is strictly required
    // by the Boot ROM to determine the boot path, we enable pull-ups on all pins for consistency.
    gpio_pins_if.set_pullup_en('1);

    // Indicate power good through a pull-up by default
    power_main_pins_if.set_pullup_en(1'b1);

    // Indicate all OTP fuses blown for the rollback counter through a pull-up by default
    rollback_counter_pins_if.set_pullup_en('1);

    // Start clock and reset generators
    sys_clk_if.set_active();

    // Hold the TAP of the debug module in reset until a test takes JTAG
    dm_jtag_if.assert_test_reset();

    uvm_config_db#(virtual clk_rst_if)::set(null, "*", "sys_clk_if", sys_clk_if);
    uvm_config_db#(virtual uart_if)::set(null, "*.env.m_uart_agent*", "vif", uart_if);
    uvm_config_db#(virtual pins_if #(NUM_GPIOS))::set(null, "*.env", "gpio_vif", gpio_pins_if);
    uvm_config_db#(virtual pins_if #(1))::set(null, "*.env", "power_main_vif", power_main_pins_if);
    uvm_config_db#(virtual pins_if #(top_port_interface_pkg::KeyWidth))::set(null, "*.env", "key_vif", key_pins_if);
    uvm_config_db#(
      virtual pins_if #(top_port_interface_pkg::RollbackCounterWidth)
    )::set(null, "*.env", "rollback_counter_vif", rollback_counter_pins_if);
    uvm_config_db#(virtual i2c_if)::set(null, "*.env.m_i2c_agent", "vif", i2c_if);
    uvm_config_db#(virtual spi_if)::set(null, "*.env.m_spi_host_agent*", "vif", spi_host_if);
    uvm_config_db#(virtual spi_if)::set(null, "*.env.m_spi_device_agent*", "vif", spi_device_if);

    // SW logger and test status interfaces.
    uvm_config_db#(virtual sw_test_status_if)::set(
        null, "*.env", "sw_test_status_vif", `SIM_SRAM_IF.u_sw_test_status_if);
    uvm_config_db#(virtual sw_logger_if)::set(
        null, "*.env", "sw_logger_vif", `SIM_SRAM_IF.u_sw_logger_if);

    uvm_config_db#(virtual rom_check_if)::set(null, "*.env", "rom_check_vif", u_rom_check_if);
    uvm_config_db#(virtual pins_if #(1))::set(null, "*.env", "mailbox_ext_irq_vif",
                                              mailbox_ext_irq_if);
    uvm_config_db#(virtual pins_if #(1))::set(null, "*.env", "debug_en_vif", debug_en_if);
    uvm_config_db#(virtual jtag_if)::set(null, "*.env.m_jtag_agent*", "vif", dm_jtag_if);

    // Run UVM test
    run_test();
  end
endmodule : tb
