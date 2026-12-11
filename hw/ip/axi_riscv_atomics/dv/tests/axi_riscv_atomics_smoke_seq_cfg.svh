// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs of axi_riscv_atomics_smoke: a hundred or so accesses from a few harts on a few words, about
// half of them LR or SC, so that every run has SCs that succeed, SCs whose word a store wrote and
// lone SCs
class axi_riscv_atomics_smoke_seq_cfg extends axi_riscv_atomics_seq_cfg;
  `uvm_object_utils(axi_riscv_atomics_smoke_seq_cfg)

  constraint smoke_c {
    num_accesses inside {[80:120]};
    num_ids inside {[2:4]};
    num_lrsc_words inside {[2:4]};
    lrsc_pct inside {[40:60]};
    store_pct inside {[20:30]};
    break_pct inside {[30:50]};
    lone_sc_pct inside {[20:30]};
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
endclass : axi_riscv_atomics_smoke_seq_cfg


function axi_riscv_atomics_smoke_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new
