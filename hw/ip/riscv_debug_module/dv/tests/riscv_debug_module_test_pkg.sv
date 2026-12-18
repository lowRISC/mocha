// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package riscv_debug_module_test_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import jtag_rv_debugger_pkg::*;
  import riscv_debug_module_env_pkg::*;
  import riscv_debug_module_seq_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  `include "riscv_debug_module_base_test.svh"
  `include "riscv_debug_module_main_test.svh"
  `include "riscv_debug_module_smoke_seq_cfg.svh"
  `include "riscv_debug_module_smoke_test.svh"
endpackage : riscv_debug_module_test_pkg
