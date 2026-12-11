// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs of the smoke test: an even mix of writes and reads and every burst type

class axi_agent_smoke_seq_cfg extends axi_agent_seq_cfg;
  `uvm_object_utils(axi_agent_smoke_seq_cfg)

  constraint num_txns_c {
    num_txns inside {[100:150]};
  }

  constraint write_pct_c {
    write_pct == 50;
  }

  constraint partial_strb_pct_c {
    partial_strb_pct == 30;
  }

  constraint burst_types_c {
    allow_fixed == 1'b1;
    allow_wrap == 1'b1;
  }

  constraint to_boundary_pct_c {
    to_boundary_pct == 15;
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
endclass : axi_agent_smoke_seq_cfg


function axi_agent_smoke_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new
