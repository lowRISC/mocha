// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package axi_riscv_atomics_env_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import axi_widths_pkg::*;
  import axi_agent_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  typedef bit [AxiMaxIdWidth-1:0]   id_t;
  typedef bit [AxiMaxAddrWidth-1:0] addr_t;

  // The accesses of a RISC-V hart on the subordinate port of the DUT
  typedef enum int unsigned {
    AccessLoad,   // Plain read
    AccessStore,  // Plain write
    AccessLr,     // Exclusive read, from LR.W or LR.D
    AccessSc      // Exclusive write, from SC.W or SC.D
  } axi_riscv_atomics_access_e;

  // What the manager port of the DUT carries for one access on its subordinate port: the same read,
  // the same write with the bytes that the access writes to memory, or nothing for a failed SC
  // (PULP documentation: the adapter forwards only successful SCs)
  typedef enum int unsigned {
    DnNone,
    DnRead,
    DnWrite
  } axi_riscv_atomics_dn_e;

  `include "axi_riscv_atomics_env_cfg.svh"
  `include "axi_riscv_atomics_exp_item.svh"
  `include "axi_riscv_atomics_predictor.svh"
  `include "axi_riscv_atomics_scoreboard.svh"
  `include "axi_riscv_atomics_env_cov.svh"
  `include "axi_riscv_atomics_env.svh"
endpackage : axi_riscv_atomics_env_pkg
