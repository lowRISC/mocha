// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs that shape the stimulus of a whole run. axi_agent_main_test creates them through the
// factory, randomizes them once, so that each seed gets its own mix of transfers, and hands them to
// axi_agent_main_vseq. A test derived from axi_agent_main_test replaces this class with a derived
// one whose constraints narrow the knobs. The sequences read the knobs when they randomize each
// transfer. The scoreboard and the predictor never read them.

class axi_agent_seq_cfg extends uvm_object;
  `uvm_object_utils(axi_agent_seq_cfg)

  // Number of random transfers in the run
  rand int unsigned num_txns;

  // Percentage of the transfers that write. The others read.
  rand int unsigned write_pct;

  // Percentage of the write beats with random strobes. The others have full strobes.
  rand int unsigned partial_strb_pct;

  // Allow FIXED and WRAP bursts. INCR bursts are always allowed.
  rand bit allow_fixed;
  rand bit allow_wrap;

  // Percentage of the transfers that are INCR bursts ending on the last byte of a 4KB page
  rand int unsigned to_boundary_pct;

  constraint num_txns_c {
    num_txns inside {[20:200]};
  }

  constraint write_pct_c {
    write_pct inside {[10:90]};
  }

  constraint partial_strb_pct_c {
    partial_strb_pct inside {[0:60]};
  }

  constraint burst_types_c {
    allow_fixed dist {1'b1 := 3, 1'b0 := 1};
    allow_wrap dist {1'b1 := 3, 1'b0 := 1};
  }

  constraint to_boundary_pct_c {
    to_boundary_pct inside {[0:30]};
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : axi_agent_seq_cfg


function axi_agent_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new

function string axi_agent_seq_cfg::convert2string();
  return $sformatf({"%0d transfers, %0d%% writes, %0d%% partial strobes, FIXED %0b, WRAP %0b, ",
                    "%0d%% ending on a 4KB page"},
                   num_txns, write_pct, partial_strb_pct, allow_fixed, allow_wrap,
                   to_boundary_pct);
endfunction : convert2string
