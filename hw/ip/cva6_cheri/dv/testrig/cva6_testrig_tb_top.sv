// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`include "rvfi_types.svh"
`include "uvm_macros.svh"
`include "dv_macros.svh"
`include "axi/assign.svh"

module cva6_testrig_tb_top;
  import uvm_pkg::*;
  import cva6_cheri_pkg::*;
  import cva6_testrig_test_pkg::*;

  localparam logic [31:0] BOOT_ADDR = 32'h8000_0000;

  cap_reg_t boot_cap;
  initial begin
    boot_cap      = REG_ROOT_CAP;
    boot_cap.addr = addrw_t'(BOOT_ADDR);
    boot_cap.hperms.int_mode = '1;
  end

  wire clk;
  wire rst_n;

  clk_rst_if    clk_if  (.clk(clk), .rst_n(rst_n));
  cva6_rvfi_if  rvfi_if (.clk(clk));
  cva6_dii_intf dii_if  (.clk(clk), .rst_n(rst_n));

  // TODO(lowRISC/mocha#916): share one source of truth with build_cva6_config() in
  // top_chip_system.sv instead of copying its overrides here.
  function automatic config_pkg::cva6_cfg_t build_cva6_config(
    config_pkg::cva6_user_cfg_t CVA6UserCfg
  );
    config_pkg::cva6_user_cfg_t cfg = CVA6UserCfg;
    config_pkg::cva6_cfg_t built;
    // Extensions
    cfg.RVZiCond                    = bit'(0);
    cfg.CvxifEn                     = bit'(0);
    // Memory map
    cfg.DmBaseAddress               = top_pkg::DebugMemBase;
    cfg.HaltAddress                 = dm::HaltAddress;
    cfg.ExceptionAddress            = dm::ExceptionAddress;
    cfg.NrExecuteRegionRules        = unsigned'(4);
    cfg.ExecuteRegionAddrBase       = 1024'({top_pkg::DRAMBase,
                                             top_pkg::DebugMemBase,
                                             top_pkg::SRAMBase,
                                             top_pkg::RomCtrlMemBase});
    cfg.ExecuteRegionLength         = 1024'({top_pkg::DRAMUsableLength,
                                             top_pkg::DebugMemLength,
                                             top_pkg::SRAMLength,
                                             top_pkg::RomCtrlMemLength});
    cfg.NrCachedRegionRules         = unsigned'(1);
    cfg.CachedRegionAddrBase        = 1024'({top_pkg::DRAMBase});
    cfg.CachedRegionLength          = 1024'({top_pkg::DRAMUsableLength});
    // RVFI-DII
    cfg.RVFI_DII                    = bit'(1);
    built = build_config_pkg::build_config(cfg);
    built.DIIIDLEN = 16;
    return built;
  endfunction
  localparam config_pkg::cva6_cfg_t CVA6Cfg = build_cva6_config(cva6_config_pkg::cva6_cfg);

  // RVFI
  localparam type rvfi_instr_t    = `RVFI_INSTR_T(CVA6Cfg);
  localparam type rvfi_csr_elmt_t = `RVFI_CSR_ELMT_T(CVA6Cfg);
  localparam type rvfi_csr_t      = `RVFI_CSR_T(CVA6Cfg, rvfi_csr_elmt_t);
  localparam type rvfi_to_iti_t   = `RVFI_TO_ITI_T(CVA6Cfg);

  // RVFI PROBES
  localparam type rvfi_probes_instr_t = `RVFI_PROBES_INSTR_T(CVA6Cfg);
  localparam type rvfi_probes_csr_t   = `RVFI_PROBES_CSR_T(CVA6Cfg);

  localparam type rvfi_probes_t = struct packed {
    rvfi_probes_csr_t csr;
    rvfi_probes_instr_t instr;
  };

  // An RVFI record and the DII ID of the instruction it retires.
  localparam type rvfi_dii_t = struct packed {
    logic [CVA6Cfg.DIIIDLEN-1:0] dii_id;
    rvfi_instr_t                 rvfi;
  };

  rvfi_probes_t rvfi_probes;
  rvfi_instr_t [CVA6Cfg.NrCommitPorts-1:0] rvfi_instr;
  rvfi_csr_t    rvfi_csr;

  top_pkg::axi_req_t  axi_req;
  top_pkg::axi_resp_t axi_resp;

  // axi_sram takes the device-side AXI types, whose IDs are wider than the
  // host-side IDs CVA6 drives (they normally gain crossbar routing bits).
  // Zero-extend request IDs and truncate them back on the response.
  top_pkg::axi_dev_req_t  sram_req;
  top_pkg::axi_dev_resp_t sram_resp;
  always_comb begin
    `AXI_SET_REQ_STRUCT(sram_req, axi_req)
    `AXI_SET_RESP_STRUCT(axi_resp, sram_resp)
  end

  cva6 #(
    .CVA6Cfg              ( CVA6Cfg                 ),
    .rvfi_probes_instr_t  ( rvfi_probes_instr_t     ),
    .rvfi_probes_csr_t    ( rvfi_probes_csr_t       ),
    .rvfi_probes_t        ( rvfi_probes_t           ),
    .axi_ar_chan_t        ( top_pkg::axi_ar_chan_t  ),
    .axi_aw_chan_t        ( top_pkg::axi_aw_chan_t  ),
    .axi_w_chan_t         ( top_pkg::axi_w_chan_t   ),
    .b_chan_t             ( top_pkg::axi_b_chan_t   ),
    .r_chan_t             ( top_pkg::axi_r_chan_t   ),
    .noc_req_t            ( top_pkg::axi_req_t      ),
    .noc_resp_t           ( top_pkg::axi_resp_t     )
  ) i_cva6 (
    .clk_i         (clk         ),
    .rst_ni        (rst_n       ),
    .boot_addr_i   (boot_cap    ),
    .hart_id_i     ('0          ),
    .irq_i         (2'b0        ),
    .ipi_i         (1'b0        ),
    .time_irq_i    (1'b0        ),
    .debug_req_i   (1'b0        ),
    .rvfi_probes_o (rvfi_probes ),
    .cvxif_resp_i  ('0          ),
    .noc_req_o     (axi_req     ),
    .noc_resp_i    (axi_resp    )
  );

  // Misaligned loads are expected stimulus. load_unit.sv warns on them by design because they raise
  // an exception, and the comparison against Sail checks that exception.
  initial begin
    $assertoff(0, i_cva6.ex_stage_i.lsu_i.i_load_unit.addr_offset0);
    $assertoff(0, i_cva6.ex_stage_i.lsu_i.i_load_unit.addr_offset1);
    $assertoff(0, i_cva6.ex_stage_i.lsu_i.i_load_unit.addr_offset2);
    $assertoff(0, i_cva6.ex_stage_i.lsu_i.i_load_unit.addr_offset3);
  end

  // 21 -> 16MB SRAM, enough to cover QCVEngine gen_cache address range (~10MB above base)
  localparam int unsigned SRAM_ADDR_WIDTH = 21;
  axi_sram #(
    .AddrWidth          (SRAM_ADDR_WIDTH),
    .SramMask           ((64'(1) << (SRAM_ADDR_WIDTH + $clog2(top_pkg::AxiDataWidth / 8))) - 1)
  ) u_axi_sram (
    .clk_i              (clk     ),
    .rst_ni             (rst_n   ),
    .axi_req_i          (sram_req ),
    .axi_resp_o         (sram_resp)
  );

  // Clear data and tag memories between tests.
  initial forever begin
    u_axi_sram.u_ram.mem          = '{default: '0};
    u_axi_sram.u_tag_ram.mem      = '{default: '0};
    @(negedge rst_n);
  end

  cva6_rvfi #(
    .CVA6Cfg              (CVA6Cfg            ),
    .rvfi_instr_t         (rvfi_instr_t       ),
    .rvfi_csr_t           (rvfi_csr_t         ),
    .rvfi_probes_instr_t  (rvfi_probes_instr_t),
    .rvfi_probes_csr_t    (rvfi_probes_csr_t  ),
    .rvfi_probes_t        (rvfi_probes_t      ),
    .rvfi_to_iti_t        (rvfi_to_iti_t      )
  ) i_cva6_rvfi (
    .clk_i         (clk         ),
    .rst_ni        (rst_n       ),
    .rvfi_probes_i (rvfi_probes ),
    .rvfi_instr_o  (rvfi_instr  ),
    .rvfi_csr_o    (rvfi_csr    ),
    .rvfi_to_iti_o (            )
  );

  // RVFI does not carry the DII ID, so take it from the scoreboard entries the RVFI probes are
  // built from. cva6_rvfi registers its outputs once, so the IDs are registered once to stay
  // aligned.
  logic [CVA6Cfg.NrCommitPorts-1:0][CVA6Cfg.DIIIDLEN-1:0] rvfi_dii_id;
  always_ff @(posedge clk) begin
    for (int i = 0; i < CVA6Cfg.NrCommitPorts; i++) begin
      rvfi_dii_id[i] <= i_cva6.commit_instr_id_commit[i].dii_id;
    end
  end

  logic      [CVA6Cfg.NrCommitPorts-1:0] rvfi_port_valid;
  rvfi_dii_t [CVA6Cfg.NrCommitPorts-1:0] rvfi_port;
  always_comb begin
    for (int i = 0; i < CVA6Cfg.NrCommitPorts; i++) begin
      rvfi_port_valid[i] = rvfi_instr[i].valid | rvfi_instr[i].trap;
      rvfi_port[i]       = '{dii_id: rvfi_dii_id[i], rvfi: rvfi_instr[i]};
    end
  end

  logic      rvfi_serial_valid;
  rvfi_dii_t rvfi_serial;
  cva6_rvfi_serializer #(
    .NrPorts (CVA6Cfg.NrCommitPorts),
    .item_t  (rvfi_dii_t           )
  ) i_rvfi_serializer (
    .clk_i   (clk              ),
    .rst_ni  (rst_n            ),
    .valid_i (rvfi_port_valid  ),
    .item_i  (rvfi_port        ),
    .valid_o (rvfi_serial_valid),
    .item_o  (rvfi_serial      )
  );

  // Instructions past the end of the test are padding, so they are not reported.
  assign rvfi_if.reset         = ~rst_n;
  assign rvfi_if.valid         = rvfi_serial_valid && rvfi_serial.dii_id < dii_if.num_insns;
  assign rvfi_if.dii_id        = rvfi_serial.dii_id;
  assign rvfi_if.insn          = rvfi_serial.rvfi.insn;
  assign rvfi_if.trap          = rvfi_serial.rvfi.trap;
  assign rvfi_if.intr          = rvfi_serial.rvfi.intr;
  assign rvfi_if.mode          = rvfi_serial.rvfi.mode;
  assign rvfi_if.ixl           = rvfi_serial.rvfi.ixl;
  assign rvfi_if.rs1_addr      = rvfi_serial.rvfi.rs1_addr;
  assign rvfi_if.rs2_addr      = rvfi_serial.rvfi.rs2_addr;
  assign rvfi_if.rs1_rdata     = rvfi_serial.rvfi.rs1_rdata;
  assign rvfi_if.rs2_rdata     = rvfi_serial.rvfi.rs2_rdata;
  assign rvfi_if.rd_addr       = rvfi_serial.rvfi.rd_addr;
  assign rvfi_if.rd_wdata      = rvfi_serial.rvfi.rd_wdata;
  assign rvfi_if.pc_rdata      = rvfi_serial.rvfi.pc_rdata;
  assign rvfi_if.pc_wdata      = rvfi_serial.rvfi.pc_wdata;
  assign rvfi_if.mem_addr      = rvfi_serial.rvfi.mem_addr;
  assign rvfi_if.mem_paddr     = rvfi_serial.rvfi.mem_paddr;
  assign rvfi_if.mem_rmask     = rvfi_serial.rvfi.mem_rmask;
  assign rvfi_if.mem_wmask     = rvfi_serial.rvfi.mem_wmask;
  assign rvfi_if.mem_rdata     = rvfi_serial.rvfi.mem_rdata;
  assign rvfi_if.mem_wdata     = rvfi_serial.rvfi.mem_wdata;
  assign rvfi_if.ext_mip       = rvfi_csr.mip;
  assign rvfi_if.ext_mcycle    = rvfi_csr.mcycle;

  // Each test instruction must retire once, in DII ID order, before any padding retires. Padding
  // retired after the whole test is not checked.
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      dii_if.num_retired <= 0;
    end else if (rvfi_serial_valid && (dii_if.num_retired < dii_if.num_insns ||
                                       rvfi_serial.dii_id < dii_if.num_insns)) begin
      if (rvfi_serial.dii_id != dii_if.num_retired) begin
        `uvm_error("tb_top", $sformatf(
          "DII ID %0d retired, expected %0d (test of %0d instructions)",
          rvfi_serial.dii_id, dii_if.num_retired, dii_if.num_insns))
      end
      dii_if.num_retired <= rvfi_serial.dii_id + 1;
    end
  end

  initial begin
    clk_if.set_active();

    fork
      clk_if.apply_reset(.reset_width_clks (100));
    join_none

    uvm_config_db#(virtual clk_rst_if)::set(null, "*", "clk_if", clk_if);
    uvm_config_db#(virtual cva6_dii_intf)::set(null, "*", "dii_if", dii_if);
    uvm_config_db#(virtual cva6_rvfi_if)::set(null, "*", "rvfi_if", rvfi_if);

    run_test();
  end

endmodule
