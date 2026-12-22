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

  // Number of workers that send random transfers at the same time, and number of transfers each
  // sends. The 17- and 256-beat bursts of axi_agent_long_bursts_seq run alongside on every run.
  rand int unsigned num_workers;
  rand int unsigned num_txns;

  // Percentage of the workers' transfers that write. The others read.
  rand int unsigned write_pct;

  // Percentage of the workers' write beats with random strobes. The others, and the beats of the
  // 17- and 256-beat bursts, have full strobes.
  rand int unsigned partial_strb_pct;

  // Allow FIXED and WRAP bursts. INCR bursts are always allowed.
  rand bit allow_fixed;
  rand bit allow_wrap;

  // The largest AxLEN of the workers' bursts, and the percentage of their transfers that are INCR
  // bursts longer than 16 beats, up to max_len + 1 beats (AMBA AXI H.c A3.4.1). Their other bursts
  // have at most 16 beats.
  rand int unsigned max_len;
  rand int unsigned long_pct;

  // Percentage of the workers' transfers that are INCR bursts ending on the last byte of a 4KB page
  rand int unsigned to_boundary_pct;

  constraint num_workers_c {
    num_workers inside {[1:8]};
  }

  constraint num_txns_c {
    num_txns inside {[10:60]};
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

  constraint len_c {
    max_len inside {[16:255]};
    max_len dist {255 := 1, [16:254] :/ 1};
    long_pct inside {[0:20]};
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
  return $sformatf({"%0d workers of %0d transfers, %0d%% writes, %0d%% partial strobes, ",
                    "FIXED %0b, WRAP %0b, AxLEN up to %0d, %0d%% long bursts, %0d%% ending on a ",
                    "4KB page"},
                   num_workers, num_txns, write_pct, partial_strb_pct, allow_fixed, allow_wrap,
                   max_len, long_pct, to_boundary_pct);
endfunction : convert2string
