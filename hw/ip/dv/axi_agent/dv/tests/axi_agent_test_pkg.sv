// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Test package for the AXI agent self-test
package axi_agent_test_pkg;

  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import axi_agent_env_pkg::*;
  import axi_agent_seq_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  `include "axi_agent_main_test.svh"
  `include "axi_agent_smoke_seq_cfg.svh"
  `include "axi_agent_smoke_test.svh"
  `include "axi_agent_wide_bus_test.svh"
  `include "axi_agent_widest_bus_test.svh"
  `include "axi_agent_narrow_id_test.svh"
  `include "axi_agent_narrow_addr_test.svh"

endpackage : axi_agent_test_pkg
