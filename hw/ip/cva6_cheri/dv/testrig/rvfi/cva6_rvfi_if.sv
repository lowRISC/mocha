// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`include "prim_assert.sv"

// CVA6 RVFI records, at most one per cycle in retirement order, each tagged with the DII ID of the
// instruction it retires.
interface cva6_rvfi_if(input logic clk);
  logic        reset;
  logic        valid;
  logic [31:0] dii_id;
  logic [31:0] insn;
  logic        trap;
  logic        intr;
  logic [1:0]  mode;
  logic [1:0]  ixl;
  logic [4:0]  rs1_addr;
  logic [4:0]  rs2_addr;
  logic [63:0] rs1_rdata;
  logic [63:0] rs2_rdata;
  logic [4:0]  rd_addr;
  logic [63:0] rd_wdata;
  logic [63:0] pc_rdata;
  logic [63:0] pc_wdata;
  logic [63:0] mem_addr;
  logic [63:0] mem_paddr;
  logic [7:0]  mem_rmask;
  logic [7:0]  mem_wmask;
  logic [63:0] mem_rdata;
  logic [63:0] mem_wdata;
  logic [63:0] ext_mip;
  logic [63:0] ext_mcycle;

  clocking monitor_cb @(posedge clk);
    input reset;
    input valid;
    input dii_id;
    input insn;
    input trap;
    input intr;
    input mode;
    input ixl;
    input rs1_addr;
    input rs2_addr;
    input rs1_rdata;
    input rs2_rdata;
    input rd_addr;
    input rd_wdata;
    input pc_rdata;
    input pc_wdata;
    input mem_addr;
    input mem_rmask;
    input mem_wmask;
    input mem_rdata;
    input mem_wdata;
    input ext_mip;
    input ext_mcycle;
  endclocking

  task automatic wait_clks(input int num);
    repeat (num) @(posedge clk);
  endtask

  // The sequence item holds 2-state values, so an X reaching TestRIG would be compared as 0.
  `ASSERT_KNOWN(ValidKnown_A, valid, clk, reset)
  `ASSERT_KNOWN_IF(InsnKnown_A,     insn,      valid, clk, reset)
  `ASSERT_KNOWN_IF(TrapKnown_A,     trap,      valid, clk, reset)
  `ASSERT_KNOWN_IF(MemRmaskKnown_A, mem_rmask, valid, clk, reset)
  `ASSERT_KNOWN_IF(MemWmaskKnown_A, mem_wmask, valid, clk, reset)
  `ASSERT_KNOWN_IF(MemAddrKnown_A,  mem_addr,  valid && (|mem_rmask || |mem_wmask), clk, reset)
  `ASSERT_KNOWN_IF(MemWdataKnown_A, mem_wdata, valid && |mem_wmask, clk, reset)
  `ASSERT_KNOWN_IF(Rs1AddrKnown_A,  rs1_addr,  valid && !trap, clk, reset)
  `ASSERT_KNOWN_IF(Rs2AddrKnown_A,  rs2_addr,  valid && !trap, clk, reset)
  `ASSERT_KNOWN_IF(Rs1RdataKnown_A, rs1_rdata, valid && !trap, clk, reset)
  `ASSERT_KNOWN_IF(Rs2RdataKnown_A, rs2_rdata, valid && !trap, clk, reset)
  `ASSERT_KNOWN_IF(RdAddrKnown_A,   rd_addr,   valid && !trap, clk, reset)
  `ASSERT_KNOWN_IF(RdWdataKnown_A,  rd_wdata,  valid && !trap, clk, reset)
  `ASSERT_KNOWN_IF(PcRdataKnown_A,  pc_rdata,  valid && !trap, clk, reset)
  `ASSERT_KNOWN_IF(PcWdataKnown_A,  pc_wdata,  valid && !trap, clk, reset)
endinterface
