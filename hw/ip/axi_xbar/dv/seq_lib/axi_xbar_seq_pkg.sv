// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package axi_xbar_seq_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import axi_widths_pkg::*;
  import axi_agent_pkg::*;
  import axi_xbar_env_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  // Where a transaction sits in the address range that it is sent to
  typedef enum int unsigned {
    PlaceAnywhere,
    PlaceFirst,    // From the first byte of the range
    PlaceLast      // Up to the last byte of the range
  } txn_place_e;

  // The direction of a transaction: a read, a write, or the one that the knobs pick
  typedef enum int unsigned {
    TxnRead,
    TxnWrite,
    TxnAnyDir
  } txn_dir_e;

  `include "axi_xbar_seq_cfg.svh"
  `include "axi_xbar_vseq_list.svh"
endpackage : axi_xbar_seq_pkg
