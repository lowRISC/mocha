// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Turns the records of several commit ports into one record per cycle, in commit-port order.
module cva6_rvfi_serializer #(
  parameter int unsigned NrPorts = 2,
  parameter type         item_t  = logic
) (
  input  logic                clk_i,
  input  logic                rst_ni,
  input  logic  [NrPorts-1:0] valid_i,
  input  item_t [NrPorts-1:0] item_i,
  output logic                valid_o,
  output item_t               item_o
);

  item_t fifo[$];

  always @(posedge clk_i, negedge rst_ni) begin
    if (!rst_ni) begin
      fifo.delete();
      valid_o <= 1'b0;
      item_o  <= '0;
    end else begin
      for (int i = 0; i < NrPorts; i++) begin
        if (valid_i[i]) begin
          fifo.push_back(item_i[i]);
        end
      end
      valid_o <= fifo.size() != 0;
      item_o  <= fifo.size() != 0 ? fifo.pop_front() : '0;
    end
  end

endmodule
