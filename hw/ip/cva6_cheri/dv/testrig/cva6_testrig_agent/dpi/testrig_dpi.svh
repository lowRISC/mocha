// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`ifndef TESTRIG_DPI_SVH
`define TESTRIG_DPI_SVH

// The layout of this must match the layout of the RVFI_DII_Execution_Packet structure in
// testrig.hh. WARNING: The fields listed here are in reverse order compared to C++. Byte offsets
// are given in brackets; see testrig.hh for what each field holds.
typedef struct packed {
  bit [7:0]  rvfi_intr;       // [87]
  bit [7:0]  rvfi_halt;       // [86]
  bit [7:0]  rvfi_trap;       // [85]
  bit [7:0]  rvfi_rd_addr;    // [84]
  bit [7:0]  rvfi_rs2_addr;   // [83]
  bit [7:0]  rvfi_rs1_addr;   // [82]
  bit [7:0]  rvfi_mem_wmask;  // [81]
  bit [7:0]  rvfi_mem_rmask;  // [80]
  bit [63:0] rvfi_mem_wdata;  // [72-79]
  bit [63:0] rvfi_mem_rdata;  // [64-71]
  bit [63:0] rvfi_mem_addr;   // [56-63]
  bit [63:0] rvfi_rd_wdata;   // [48-55]
  bit [63:0] rvfi_rs2_data;   // [40-47]
  bit [63:0] rvfi_rs1_data;   // [32-39]
  bit [63:0] rvfi_insn;       // [24-31]
  bit [63:0] rvfi_pc_wdata;   // [16-23]
  bit [63:0] rvfi_pc_rdata;   // [8-15]
  bit [63:0] rvfi_order;      // [0-7]
} testrig_rvfi_exec_pkt_t;

import "DPI-C" function chandle testrig_create();
import "DPI-C" function bit testrig_get_next_instruction(
    chandle          testrig_conn,
    output bit[31:0] dii_insn,
    output bit[15:0] dii_time,
    output bit[7:0]  dii_cmd
);
import "DPI-C" function void testrig_send_rvfi_halt(chandle testrig_conn);
import "DPI-C" function void testrig_send_exec_pkt(
    chandle                 testrig_conn,
    testrig_rvfi_exec_pkt_t exec_pkt
);
import "DPI-C" function bit testrig_connection_closed(chandle testrig_conn);

`endif
