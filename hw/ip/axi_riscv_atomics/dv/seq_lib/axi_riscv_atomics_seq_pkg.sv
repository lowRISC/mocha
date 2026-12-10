// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package axi_riscv_atomics_seq_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import axi_widths_pkg::*;
  import axi_agent_pkg::*;
  import axi_riscv_atomics_env_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  // The accesses go to DRAM, the region that the adapter serves in the Mocha memory map
  // (doc/ref/arch.md). Each word that LR and SC use sits in the first doubleword of a 256-byte
  // block of its own, so the 128 bytes that a subordinate may monitor for an exclusive access (AMBA
  // AXI H.c A7.2.4) never hold another word. The loads and stores of data use the 4KB page after
  // these blocks.
  parameter addr_t       DramBase       = 64'h8000_0000;
  parameter addr_t       LrscBase       = DramBase;
  parameter int unsigned LrscBlockBytes = 256;
  parameter int unsigned MaxLrscWords   = 8;
  parameter addr_t       DataBase       = LrscBase + 4096;
  parameter int unsigned DataBytes      = 4096;

  `include "axi_riscv_atomics_seq_cfg.svh"
  `include "axi_riscv_atomics_vseq_list.svh"
endpackage : axi_riscv_atomics_seq_pkg
