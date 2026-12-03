// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// A stand-in for `sw_logger_if`, which cannot be reused in a Verilator build because it is
// written against UVM. Its port list is deliberately the same, so both testbenches hang the SW log
// monitor off the same `sim_sram_axi_if` signals.
//
// The SW writes the address of a `log_fields_t` entry followed by one word per format argument.
// The C++ side (`sw_dv_dpi.cc`) reassembles the stream, looks the entry up in the database it
// harvested from the firmware ELF, and prints the formatted message.
module sw_dv_log_dpi #(
  // Address the SW logs are written to, i.e. sw_dv_pkg::SW_DV_LOG_ADDR. This is a parameter rather
  // than a testbench-assigned variable, as in sw_logger_if, so that it cannot be sampled before
  // the testbench has set it.
  parameter bit [31:0] SwLogAddr = '0
) (
  input logic        clk_i,
  input logic        rst_ni,
  input logic        wr_valid, // Qualified write access
  input logic [31:0] addr,     // Incoming addr
  input logic [31:0] data      // Incoming data
);

  import "DPI-C" function void mocha_sw_log_write(input int unsigned data);
  import "DPI-C" function void mocha_sw_log_reset();

  always @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      // Drop a half-collected entry, as sw_logger_if does on reset
      mocha_sw_log_reset();
    end else if (wr_valid && (addr == SwLogAddr)) begin
      mocha_sw_log_write(data);
    end
  end

endmodule : sw_dv_log_dpi
