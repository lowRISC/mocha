// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs that shape the stimulus of a whole run. axi_xbar_main_test creates them through the
// factory, randomizes them once, so that each seed gets its own mix of transactions, and hands them
// to axi_xbar_main_vseq, which picks each transaction from them. A test that runs the main sequence
// replaces this class with a derived one whose constraints narrow the knobs. The scoreboard and the
// coverage never read them.
class axi_xbar_seq_cfg extends uvm_object;
  `uvm_object_utils(axi_xbar_seq_cfg)

  // The number of transactions that each host port sends, at least the read and the write to every
  // device range and to one other range that start the run
  rand int unsigned num_txns;

  // Percentage of the transactions that are writes
  rand int unsigned write_pct;

  // Percentage of the transactions sent to an address that no rule of the address map matches
  rand int unsigned unmapped_pct;

  // Percentage of the transactions that are FIXED bursts, and of those that are WRAP bursts. The
  // others are INCR bursts.
  rand int unsigned fixed_pct;
  rand int unsigned wrap_pct;

  // The number of beats of the longest INCR burst
  rand int unsigned max_incr_beats;

  // Percentage of the write beats with random strobes. The others have all the strobes of the
  // beat set.
  rand int unsigned partial_strb_pct;

  // The longest latency of a device response, in cycles
  rand int unsigned max_dev_latency;

  constraint num_c {
    num_txns inside {[2 * (NumAddrRules + 1):1000]};
    max_incr_beats inside {[1:256]};
    max_dev_latency <= 20;
  }

  constraint pct_c {
    write_pct <= 100;
    unmapped_pct <= 100;
    fixed_pct <= 100;
    wrap_pct <= 100;
    fixed_pct + wrap_pct <= 100;
    partial_strb_pct <= 100;
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : axi_xbar_seq_cfg


function axi_xbar_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new

function string axi_xbar_seq_cfg::convert2string();
  return $sformatf({"%0d transactions per host port, %0d%% writes, %0d%% unmapped, %0d%% FIXED, ",
                    "%0d%% WRAP, INCR bursts of up to %0d beats, %0d%% partial strobes, device ",
                    "latency up to %0d cycles"},
                   num_txns, write_pct, unmapped_pct, fixed_pct, wrap_pct, max_incr_beats,
                   partial_strb_pct, max_dev_latency);
endfunction : convert2string
