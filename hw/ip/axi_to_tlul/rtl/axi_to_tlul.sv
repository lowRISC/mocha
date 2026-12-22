// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// AXI to TL-UL conversion block:
// Converts AXI requests to TL-UL requests and performs any necessary data resizing

`include "prim_assert.sv"
`include "axi/typedef.svh"

module axi_to_tlul #(
  // AXI4+ATOP request type
  parameter type         axi_req_t    = logic,
  // AXI4+ATOP response type
  parameter type         axi_resp_t   = logic,
  // AXI4+ATOP address width
  parameter int unsigned AxiAddrWidth = 0,
  // AXI4+ATOP data width
  parameter int unsigned AxiDataWidth = 0,
  // AXI4+ATOP ID width
  parameter int unsigned AxiIdWidth   = 0,
  // AXI4+ATOP user signal width
  parameter int unsigned AxiUserWidth = 0,
  // AXI4+ATOP channel structs
  parameter type         aw_chan_t    = logic,
  parameter type         w_chan_t     = logic,
  parameter type         b_chan_t     = logic,
  parameter type         ar_chan_t    = logic,
  parameter type         r_chan_t     = logic,
  // TL-UL address width
  parameter int unsigned TlAddrWidth  = 0,
  // TL-UL data width
  parameter int unsigned TlDataWidth  = 0
) (
  // Clocking and reset
  input  logic clk_i,
  input  logic rst_ni,

  // AXI4+ATOP subordinate request input
  input  axi_req_t  axi_req_i,
  // AXI4+ATOP subordinate response output
  output axi_resp_t axi_resp_o,

  // TL-UL request property
  input  prim_mubi_pkg::mubi4_t instr_type_i,

  // TL-UL manager interface
  output tlul_pkg::tl_h2d_t tl_o,
  input  tlul_pkg::tl_d2h_t tl_i
);

  // Currently only supports 64-bit AXI data to 32-bit TL-UL data conversion
  `ASSERT_INIT(AXIDataWidth64, AxiDataWidth == 64)
  `ASSERT_INIT(TLULDataWidth32, TlDataWidth == 32)

  // 32-bit AXI types
  typedef logic [AxiIdWidth-1:0]    id_t;
  typedef logic [AxiUserWidth-1:0]  user_t;
  typedef logic [TlDataWidth-1:0]   data_dw_t;
  typedef logic [TlDataWidth/8-1:0] strb_dw_t;

  `AXI_TYPEDEF_W_CHAN_T(axi_dw_w_chan_t, data_dw_t, strb_dw_t, user_t)
  `AXI_TYPEDEF_R_CHAN_T(axi_dw_r_chan_t, data_dw_t, id_t, user_t)
  `AXI_TYPEDEF_REQ_T(axi_dw_req_t, aw_chan_t, axi_dw_w_chan_t, ar_chan_t)
  `AXI_TYPEDEF_RESP_T(axi_dw_resp_t, b_chan_t, axi_dw_r_chan_t)

  // Filtered AXI requests without ATOPs
  axi_req_t  axi_filtered_req;
  axi_resp_t axi_filtered_resp;

  // 32-bit AXI requests
  axi_dw_req_t  axi_dw_req;
  axi_dw_resp_t axi_dw_resp;
  axi_dw_req_t  axi_dw_req_cut;
  axi_dw_resp_t axi_dw_resp_cut;

  // 32-bit memory format signals
  logic                       mem32_req;
  logic                       mem32_gnt;
  logic                       mem32_we;
  logic [(TlDataWidth/8)-1:0] mem32_be;
  logic [AxiAddrWidth-1:0]    mem32_addr;
  logic [TlDataWidth-1:0]     mem32_wdata;
  logic                       mem32_rvalid;
  logic [TlDataWidth-1:0]     mem32_rdata;

  // Truncated address bits are not used
  logic unused_mem_addr_bits;
  assign unused_mem_addr_bits = |mem32_addr[AxiAddrWidth-1:TlAddrWidth];

  // ATOP filtering
  // Returns SLVERR on receiving an ATOP request
  axi_atop_filter #(
    .AxiIdWidth      ( AxiIdWidth ),
    .AxiMaxWriteTxns ( 1          ),
    .axi_req_t       ( axi_req_t  ),
    .axi_resp_t      ( axi_resp_t )
  ) u_atop_filter (
    .clk_i      (clk_i),
    .rst_ni     (rst_ni),
    .slv_req_i  (axi_req_i),
    .slv_resp_o (axi_resp_o),
    .mst_req_o  (axi_filtered_req),
    .mst_resp_i (axi_filtered_resp)
  );

  // AXI to 32-bit AXI
  axi_dw_converter #(
    .AxiMaxReads         ( 1               ),
    .AxiSlvPortDataWidth ( AxiDataWidth    ),
    .AxiMstPortDataWidth ( TlDataWidth     ),
    .AxiAddrWidth        ( AxiAddrWidth    ),
    .AxiIdWidth          ( AxiIdWidth      ),
    .aw_chan_t           ( aw_chan_t       ),
    .mst_w_chan_t        ( axi_dw_w_chan_t ),
    .slv_w_chan_t        ( w_chan_t        ),
    .b_chan_t            ( b_chan_t        ),
    .ar_chan_t           ( ar_chan_t       ),
    .mst_r_chan_t        ( axi_dw_r_chan_t ),
    .slv_r_chan_t        ( r_chan_t        ),
    .axi_mst_req_t       ( axi_dw_req_t    ),
    .axi_mst_resp_t      ( axi_dw_resp_t   ),
    .axi_slv_req_t       ( axi_req_t       ),
    .axi_slv_resp_t      ( axi_resp_t      )
  ) u_axi_downsize (
    .clk_i  (clk_i),
    .rst_ni (rst_ni),

    // External AXI interface
    .slv_req_i  (axi_filtered_req),
    .slv_resp_o (axi_filtered_resp),

    // 32-bit AXI interface
    .mst_req_o  (axi_dw_req),
    .mst_resp_i (axi_dw_resp)
  );

  // Cut combinatorial path between axi_dw_converter and axi_to_mem
  axi_cut #(
    .aw_chan_t  ( aw_chan_t       ),
    .w_chan_t   ( axi_dw_w_chan_t ),
    .b_chan_t   ( b_chan_t        ),
    .ar_chan_t  ( ar_chan_t       ),
    .r_chan_t   ( axi_dw_r_chan_t ),
    .axi_req_t  ( axi_dw_req_t    ),
    .axi_resp_t ( axi_dw_resp_t   )
  ) u_axi_cut (
    .clk_i  (clk_i),
    .rst_ni (rst_ni),

    .slv_req_i  (axi_dw_req),
    .slv_resp_o (axi_dw_resp),

    .mst_req_o  (axi_dw_req_cut),
    .mst_resp_i (axi_dw_resp_cut)
  );

  // 32-bit AXI to 32-bit mem
  axi_to_mem #(
    .axi_req_t  ( axi_dw_req_t  ),
    .axi_resp_t ( axi_dw_resp_t ),
    .AddrWidth  ( AxiAddrWidth  ),
    .DataWidth  ( TlDataWidth   ),
    .IdWidth    ( AxiIdWidth    ),
    .NumBanks   ( 1             )
  ) u_axi_to_mem (
    .clk_i  (clk_i),
    .rst_ni (rst_ni),

    // 32-bit AXI interface
    .busy_o     ( ),
    .axi_req_i  (axi_dw_req_cut),
    .axi_resp_o (axi_dw_resp_cut),

    // Memory interface
    .mem_req_o    (mem32_req),
    .mem_gnt_i    (mem32_gnt),
    .mem_addr_o   (mem32_addr),
    .mem_wdata_o  (mem32_wdata),
    .mem_strb_o   (mem32_be),
    .mem_atop_o   ( ),
    .mem_we_o     (mem32_we),
    .mem_rvalid_i (mem32_rvalid),
    .mem_rdata_i  (mem32_rdata)
  );

  // Check that address bits outside TL address width are zeros
  `ASSERT(AxiToTlAddrUpperZeroed,
          mem32_req && mem32_gnt |-> mem32_addr[AxiAddrWidth-1:TlAddrWidth] === '0)

  // 32-bit mem to TL-UL
  tlul_adapter_host #(
    .EnableDataIntgGen      ( 1 ),
    .EnableRspDataIntgCheck ( 1 )
  ) u_tlul_host_adapter (
    .clk_i  (clk_i),
    .rst_ni (rst_ni),

    .req_i        (mem32_req),
    .gnt_o        (mem32_gnt),
    .addr_i       (mem32_addr[TlAddrWidth-1:0]),
    .we_i         (mem32_we),
    .wdata_i      (mem32_wdata),
    .wdata_intg_i ('0),
    .be_i         (mem32_be),
    .instr_type_i (instr_type_i),
    .user_rsvd_i  ('0),

    .valid_o      (mem32_rvalid),
    .rdata_o      (mem32_rdata),
    .rdata_intg_o ( ),
    .err_o        ( ),
    .intg_err_o   ( ),

    .tl_o (tl_o),
    .tl_i (tl_i)
  );

  // AXI output assertions
  `ASSERT_KNOWN(AwReadyKnownO_A, axi_resp_o.aw_ready)
  `ASSERT_KNOWN(ArReadyKnownO_A, axi_resp_o.ar_ready)
  `ASSERT_KNOWN(WReadyKnownO_A, axi_resp_o.w_ready)
  `ASSERT_KNOWN(BValidKnownO_A, axi_resp_o.b_valid)
  `ASSERT_KNOWN(RValidKnownO_A, axi_resp_o.r_valid)
  `ASSERT_KNOWN_IF(BKnownO_A, axi_resp_o.b, axi_resp_o.b_valid)

  // TileLink output assertions
  `ASSERT_KNOWN(TlAValidKnownO_A, tl_o.a_valid)
  `ASSERT_KNOWN(TlDReadyKnownO_A, tl_o.d_ready)

endmodule
