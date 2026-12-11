// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package axi_riscv_atomics_test_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import axi_riscv_atomics_env_pkg::*;
  import axi_riscv_atomics_seq_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  `include "axi_riscv_atomics_base_test.svh"
  `include "axi_riscv_atomics_main_test.svh"
  `include "axi_riscv_atomics_smoke_seq_cfg.svh"
  `include "axi_riscv_atomics_smoke_test.svh"
endpackage : axi_riscv_atomics_test_pkg
