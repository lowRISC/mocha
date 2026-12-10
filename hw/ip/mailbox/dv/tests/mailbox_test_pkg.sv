// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package mailbox_test_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import mailbox_env_pkg::*;
  import mailbox_seq_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  `include "mailbox_base_test.svh"
  `include "mailbox_main_test.svh"
  `include "mailbox_smoke_seq_cfg.svh"
  `include "mailbox_smoke_test.svh"
  `include "mailbox_csr_hw_reset_test.svh"
  `include "mailbox_csr_rw_test.svh"
  `include "mailbox_csr_bit_bash_test.svh"
  `include "mailbox_csr_aliasing_test.svh"
endpackage : mailbox_test_pkg
