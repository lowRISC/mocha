// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs of axi_to_tlul_smoke: a hundred or so bursts of every type, about half of them writes, a
// fifth or more of a single beat, INCR bursts up to 256 beats and many partial strobes
class axi_to_tlul_smoke_seq_cfg extends axi_to_tlul_seq_cfg;
  `uvm_object_utils(axi_to_tlul_smoke_seq_cfg)

  constraint smoke_c {
    num_bursts inside {[80:120]};
    write_pct inside {[40:60]};
    fixed_pct inside {[15:30]};
    wrap_pct inside {[15:30]};
    single_pct inside {[20:40]};
    max_incr_len inside {[127:255]};
    partial_strb_pct inside {[30:70]};
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
endclass : axi_to_tlul_smoke_seq_cfg


function axi_to_tlul_smoke_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new
