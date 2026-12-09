// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Holds the instructions of the current TestRIG test, indexed by DII ID.
interface cva6_dii_intf (
  input clk,
  input rst_n
);

  // Fed to the core for every DII ID past the end of the test.
  localparam logic [31:0] PADDING_INSTR = 32'h13;

  logic [31:0] instr_buffer [$];

  // instr_buffer.size(), kept as a variable so continuous assignments can use it.
  int unsigned num_insns;

  // Test instructions the core has retired since the last reset, driven by the testbench.
  int unsigned num_retired;

  function automatic void push_instr(logic [31:0] instr);
    instr_buffer.push_back(instr);
    num_insns = instr_buffer.size();
  endfunction

  function automatic void clear();
    instr_buffer.delete();
    num_insns = 0;
  endfunction

  function automatic logic [31:0] get_instr(int dii_id);
    if (dii_id < 0 || dii_id >= instr_buffer.size()) begin
      return PADDING_INSTR;
    end
    return instr_buffer[dii_id];
  endfunction

  function automatic logic is_compressed(int dii_id);
    return get_instr(dii_id)[1:0] != 2'b11;
  endfunction

endinterface : cva6_dii_intf
