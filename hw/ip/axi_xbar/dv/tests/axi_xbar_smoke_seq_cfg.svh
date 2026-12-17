// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs of axi_xbar_smoke: a hundred or so transactions per host port, mostly INCR bursts, a tenth
// or more of them to unmapped addresses, and random strobes on a tenth or more of the write beats
class axi_xbar_smoke_seq_cfg extends axi_xbar_seq_cfg;
  `uvm_object_utils(axi_xbar_smoke_seq_cfg)

  constraint smoke_c {
    num_txns inside {[100:200]};
    write_pct inside {[40:60]};
    unmapped_pct inside {[10:20]};
    fixed_pct inside {[10:20]};
    wrap_pct inside {[10:20]};
    max_incr_beats inside {[16:256]};
    partial_strb_pct inside {[10:50]};
    max_dev_latency inside {[0:8]};
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
endclass : axi_xbar_smoke_seq_cfg


function axi_xbar_smoke_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new
