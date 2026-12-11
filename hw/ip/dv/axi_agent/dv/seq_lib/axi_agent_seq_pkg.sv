// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Sequences of the AXI agent self-test. They depend on the environment, never the reverse.
package axi_agent_seq_pkg;

  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import dv_lib_pkg::*;
  import axi_widths_pkg::*;
  import axi_agent_pkg::*;
  import axi_agent_env_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  `include "axi_agent_seq_cfg.svh"
  `include "axi_agent_busy_bytes.svh"
  `include "axi_agent_transfer_seq.svh"
  `include "axi_agent_random_seq.svh"
  `include "axi_agent_long_bursts_seq.svh"
  `include "axi_agent_main_vseq.svh"

endpackage : axi_agent_seq_pkg
