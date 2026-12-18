// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package riscv_debug_module_seq_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import dv_base_reg_pkg::*;
  import csr_utils_pkg::*;
  import jtag_agent_pkg::*;
  import jtag_dmi_agent_pkg::*;
  import jtag_rv_debugger_pkg::*;
  import axi_widths_pkg::*;
  import axi_agent_pkg::*;
  import riscv_debug_module_env_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  // The longest wait of a step for the debug module, the hart or the system to answer, in ns
  parameter int unsigned StepTimeoutNs = 2_000_000;

  `include "riscv_debug_module_seq_cfg.svh"
  `include "riscv_debug_module_vseq_list.svh"
endpackage : riscv_debug_module_seq_pkg
