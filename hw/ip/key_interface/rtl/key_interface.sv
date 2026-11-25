// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Key interface:
// Provides software read-writable registers for a 256-bit key to be
// exposed on the Mocha top via a dedicated port.

`include "prim_assert.sv"

module key_interface #(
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

  // Key interface port
  output logic [key_interface_pkg::KeyWidth-1:0] key_o
);

  // Memory parameters
  localparam int unsigned MemDepth     = key_interface_pkg::KeyWidth / AxiDataWidth;
  localparam int unsigned MemAddrWidth = $clog2(MemDepth);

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

  // Flip-flop memory storing all fields
  // This needs to be implemented with flip-flops so that its entire content
  // can be output through a port.
  logic [MemDepth-1:0][AxiDataWidth-1:0] memory;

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
    .axi_req_i  (axi_req_i),
    .axi_resp_o (axi_resp_o),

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

  // Flip-flop memory logic
  always_ff @ (posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      memory <= '0;
    end else if (mem_req) begin
      // Always read the current address
      mem_rdata <= memory[mem_word_addr];

      // Per-bit write if mem_we is high
      if (mem_we) begin
        for (int i = 0; i < AxiDataWidth; ++i) begin
          if (mem_wmask[i]) begin
            memory[mem_word_addr][i] <= mem_wdata[i];
          end
        end
      end
    end
  end

  // Expose key on dedicated port
  always_comb begin
    for (int i = 0; i < MemDepth; ++i) begin
      key_o[i*AxiDataWidth +: AxiDataWidth] = memory[i];
    end
  end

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
