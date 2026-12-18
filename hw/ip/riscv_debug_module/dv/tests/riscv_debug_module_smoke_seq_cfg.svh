// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs of riscv_debug_module_smoke: one or two halt rounds, a few system bus rounds, one ndmreset
// and short delays
class riscv_debug_module_smoke_seq_cfg extends riscv_debug_module_seq_cfg;
  `uvm_object_utils(riscv_debug_module_smoke_seq_cfg)

  constraint smoke_c {
    num_halt_rounds inside {[1:2]};
    num_sba_rounds inside {[1:3]};
    num_ndmresets == 1;
    hart_delay_max <= 20;
    ack_delay_max <= 20;
    ndmreset_hold_max <= 20;
    sys_latency_max <= 8;
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
endclass : riscv_debug_module_smoke_seq_cfg


function riscv_debug_module_smoke_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new
