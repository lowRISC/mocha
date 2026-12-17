// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package uart16550_seq_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import tl_agent_pkg::*;
  import uart_agent_pkg::*;
  import uart16550_env_pkg::*;
  import dv_base_reg_pkg::*;
  import csr_utils_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  `include "uart16550_base_vseq.sv"
  `include "uart16550_main_vseq.sv"
  `include "uart16550_csr_vseq.sv"
  `include "uart16550_csr_banking_vseq.sv"
endpackage
