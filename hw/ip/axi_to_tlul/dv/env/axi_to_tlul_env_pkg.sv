// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package axi_to_tlul_env_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import axi_widths_pkg::*;
  import axi_agent_pkg::*;
  import tl_agent_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  typedef bit [AxiMaxAddrWidth-1:0] addr_t;

  // The interface that drives instr_type_i of the DUT
  typedef virtual pins_if #(prim_mubi_pkg::MuBi4Width) instr_type_vif_t;

  // Widths of the TL-UL port of the DUT: 32-bit addresses and 32-bit words
  parameter int unsigned TlAddrWidth = 32;
  parameter int unsigned TlDataWidth = 32;
  parameter int unsigned TlWordBytes = TlDataWidth / 8;

  // The TL-UL access that the predictor expects for the bytes of one AXI beat in one TL-UL word
  typedef struct {
    // Zero-based beat of the burst
    int unsigned beat;
    // Address of the word
    addr_t word_addr;
    // The bytes of the word that the beat carries
    bit [TlWordBytes-1:0] lanes;
    // For a write, the bytes of the word that the beat writes, and their data. A word with no byte
    // to write may carry a write with an empty mask, or nothing.
    bit [TlWordBytes-1:0] mask;
    bit [TlDataWidth-1:0] data;
  } axi_to_tlul_access_t;

  // Whether the converter supports a burst: INCR of any length, or FIXED of one beat. It answers
  // the others with SLVERR and no TL-UL access.
  function automatic bit is_supported_burst(burst_e burst, int unsigned len);
    return (burst == BurstIncr) || ((burst == BurstFixed) && (len == 0));
  endfunction : is_supported_burst

  `include "axi_to_tlul_env_cfg.svh"
  `include "axi_to_tlul_exp_item.svh"
  `include "axi_to_tlul_predictor.svh"
  `include "axi_to_tlul_scoreboard.svh"
  `include "axi_to_tlul_env_cov.svh"
  `include "axi_to_tlul_env.svh"
endpackage : axi_to_tlul_env_pkg
