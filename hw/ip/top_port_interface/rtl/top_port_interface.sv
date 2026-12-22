// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Top port interface:
// Provides software read-writable registers for specific Mocha top ports.

`include "prim_assert.sv"

module top_port_interface #(
  // AXI4+ATOP request type
  parameter type         axi_req_t    = logic,
  // AXI4+ATOP response type
  parameter type         axi_resp_t   = logic,
  // AXI4+ATOP address width
  parameter int unsigned AxiAddrWidth = 0,
  // AXI4+ATOP data width
  parameter int unsigned AxiDataWidth = 0,
  // AXI4+ATOP ID width
  parameter int unsigned AxiIdWidth   = 0
) (
  // Clock and reset
  input  logic clk_i,
  input  logic rst_ni,

  // Capability AXI interface
  input  axi_req_t  axi_req_i,
  output axi_resp_t axi_resp_o,

  // External key
  output logic [top_port_interface_pkg::KeyWidth-1:0] key_o,

  // Rollback counter value
  input  logic [top_port_interface_pkg::RollbackCounterWidth-1:0] rollback_counter_i
);

  // Field parameters
  // Memory depths sufficient to contain each field
  localparam int unsigned KeyMemDepth =
    (top_port_interface_pkg::KeyWidth + AxiDataWidth - 1) / AxiDataWidth;
  localparam int unsigned RollbackCounterMemDepth =
    (top_port_interface_pkg::RollbackCounterWidth + AxiDataWidth - 1) / AxiDataWidth;

  // Memory parameters
  localparam int unsigned MemDepth     = KeyMemDepth + RollbackCounterMemDepth;
  localparam int unsigned MemAddrWidth = $clog2(MemDepth);

  // This module assumes the key width is a multiple of the AXI data width
  `ASSERT_INIT(KeyWidthMultipleOfAxiData, (top_port_interface_pkg::KeyWidth % AxiDataWidth) === 0)

  // Filtered AXI requests without ATOPs
  axi_req_t  axi_filtered_req;
  axi_resp_t axi_filtered_resp;

  // Memory format signals
  logic                        mem_req;
  logic                        mem_we;
  logic [(AxiDataWidth/8)-1:0] mem_be;
  logic [AxiAddrWidth-1:0]     mem_addr;
  logic [AxiDataWidth-1:0]     mem_wdata;
  logic                        mem_rvalid;
  logic [AxiDataWidth-1:0]     mem_rdata;
  logic [MemAddrWidth-1:0]     mem_word_addr;
  logic [AxiDataWidth-1:0]     mem_wmask;

  // Read-only packed memory content
  logic [(MemDepth*AxiDataWidth)-1:0] memory;

  // Key register
  logic [top_port_interface_pkg::KeyWidth-1:0] key_d;
  logic [top_port_interface_pkg::KeyWidth-1:0] key_q;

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

  // AXI to memory conversion
  axi_to_mem #(
    .axi_req_t  ( axi_req_t    ),
    .axi_resp_t ( axi_resp_t   ),
    .AddrWidth  ( AxiAddrWidth ),
    .DataWidth  ( AxiDataWidth ),
    .IdWidth    ( AxiIdWidth   ),
    .NumBanks   ( 1            )
  ) u_axi_to_mem (
    .clk_i  (clk_i),
    .rst_ni (rst_ni),

    .busy_o     ( ),
    .axi_req_i  (axi_filtered_req),
    .axi_resp_o (axi_filtered_resp),

    .mem_req_o    (mem_req),
    .mem_gnt_i    (1'b1),
    .mem_addr_o   (mem_addr),
    .mem_wdata_o  (mem_wdata),
    .mem_strb_o   (mem_be),
    .mem_atop_o   ( ),
    .mem_we_o     (mem_we),
    .mem_rvalid_i (mem_rvalid),
    .mem_rdata_i  (mem_rdata)
  );

  // Single-cycle read response
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      mem_rvalid <= 1'b0;
    end else begin
      mem_rvalid <= mem_req; // Generate rvalid strobes even for writes
    end
  end

  // Remove base offset and convert byte address to word address
  assign mem_word_addr = mem_addr[$clog2(AxiDataWidth / 8) +: MemAddrWidth];

  // Other bits of the byte address are unused
  logic unused_mem_addr_bits;
  assign unused_mem_addr_bits = |{
    mem_addr[AxiAddrWidth - 1 : $clog2(AxiDataWidth / 8) + MemAddrWidth],
    mem_addr[$clog2(AxiDataWidth / 8) - 1 : 0]
  };

  // Unused byte offset should be zero
  `ASSERT(UnusedLowerAddrZeroed, mem_req |-> mem_addr[$clog2(AxiDataWidth / 8) - 1 : 0] === '0)

  // Convert byte write enable to bit write enable
  always_comb begin
    for (int i = 0; i < (AxiDataWidth / 8); ++i) begin
      mem_wmask[i*8 +: 8] = {8{mem_be[i]}};
    end
  end

  // Key write logic
  // This assumes the key is located at the start of the memory space
  always_comb begin
    key_d = key_q;

    if (
      mem_req && mem_we &&
      32'(mem_word_addr) < KeyMemDepth
    ) begin
      // Per-bit write
      for (int i = 0; i < AxiDataWidth; ++i) begin
        if (mem_wmask[i]) begin
          key_d[32'(mem_word_addr) * AxiDataWidth + i] = mem_wdata[i];
        end
      end
    end
  end

  // Packed memory contents
  always_comb begin
    // Memory content is 0 by default
    memory = '0;

    // Key field
    memory[0 +: top_port_interface_pkg::KeyWidth] = key_q;

    // Rollabck counter
    memory[top_port_interface_pkg::KeyWidth +: top_port_interface_pkg::RollbackCounterWidth] = rollback_counter_i;
  end

  // Memory read logic
  always_ff @(posedge clk_i) begin
    if (mem_req) begin
      // Always read the current address
      mem_rdata <= memory[mem_word_addr * AxiDataWidth +: AxiDataWidth];
    end
  end

  // Key register logic
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      key_q <= '0;
    end else begin
      key_q <= key_d;
    end
  end

  // Expose key on dedicated port
  assign key_o = key_q;

  // Output known assertions
  `ASSERT_KNOWN(AwReadyKnownO_A, axi_resp_o.aw_ready)
  `ASSERT_KNOWN(ArReadyKnownO_A, axi_resp_o.ar_ready)
  `ASSERT_KNOWN(WReadyKnownO_A, axi_resp_o.w_ready)
  `ASSERT_KNOWN(BValidKnownO_A, axi_resp_o.b_valid)
  `ASSERT_KNOWN(RValidKnownO_A, axi_resp_o.r_valid)
  `ASSERT_KNOWN_IF(BKnownO_A, axi_resp_o.b, axi_resp_o.b_valid)
  `ASSERT_KNOWN_IF(RKnownO_A, axi_resp_o.r, axi_resp_o.r_valid)
  `ASSERT_KNOWN(KeyKnownO_A, key_o)

endmodule
