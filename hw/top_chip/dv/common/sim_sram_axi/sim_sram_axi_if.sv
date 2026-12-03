// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Monitors the AXI port of sim_sram_axi_sink, the SW-DV window, and pairs each SW write into it for
// 'sw_test_status_if' and 'sw_logger_if', which the testbench tops connect here to capture SW test
// results and SW log messages.
interface sim_sram_axi_if (
  input logic clk_i,
  input logic rst_ni
);
  import top_pkg::*;

  // Control signals set by the Testbench
  logic [31:0] start_addr;
  logic [31:0] sw_dv_size;
  logic [31:0] hw_id_addr;
  logic [31:0] hw_id;

  // Monitor signals driven by the Sink
  axi_dev_req_t  req;
  axi_dev_resp_t resp;

  // A "Simulation Write" pairs each accepted AW with the first W beat of its burst. Write data
  // follows AW order, but either channel may be accepted first (AMBA AXI H.c A3.3.1).
  logic                    wr_valid;
  logic [AxiAddrWidth-1:0] wr_addr;
  logic [AxiDataWidth-1:0] wr_data;

  logic [AxiAddrWidth-1:0] aw_addr_q[$];
  logic [AxiDataWidth-1:0] w_data_q[$];
  logic                    w_first;  // The next W beat starts a burst

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      aw_addr_q.delete();
      w_data_q.delete();
      w_first  <= 1'b1;
      wr_valid <= 1'b0;
      wr_addr  <= '0;
      wr_data  <= '0;
    end else begin
      if (req.aw_valid && resp.aw_ready) begin
        aw_addr_q.push_back(req.aw.addr);
      end
      if (req.w_valid && resp.w_ready) begin
        if (w_first) begin
          w_data_q.push_back(req.w.data);
        end
        w_first <= req.w.last;
      end
      wr_valid <= 1'b0;
      if (aw_addr_q.size() > 0 && w_data_q.size() > 0) begin
        wr_valid <= 1'b1;
        wr_addr  <= aw_addr_q.pop_front();
        wr_data  <= w_data_q.pop_front();
      end
    end
  end

  // The bound monitors are 32-bit, so they only ever see the low half of the address and of the
  // write data. These checks live here, next to the signals the monitors read. They compile to
  // nothing under Verilator.
  `ASSERT(AddrUpperBitsZero_A,
    req.aw_valid |-> (req.aw.addr[top_pkg::AxiAddrWidth-1:32] == 0), clk_i, !rst_ni)

  `ASSERT(DataUpperBitsZero_A,
    req.w_valid |-> (req.w.strb[top_pkg::AxiStrbWidth-1:4] == 0), clk_i, !rst_ni)

  // Every write into the window must be a 32-bit store to the low four byte lanes, which is what
  // the SW does (sw/device/lib/hal/dv.h)
  `ASSERT(DataLowWordStrobed_A, req.w_valid |-> (req.w.strb[3:0] == 4'hF), clk_i, !rst_ni)

endinterface : sim_sram_axi_if
