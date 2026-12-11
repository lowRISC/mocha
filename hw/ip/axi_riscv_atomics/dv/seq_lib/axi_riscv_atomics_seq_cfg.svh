// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs that shape the stimulus of a whole run. axi_riscv_atomics_main_test creates them through
// the factory, randomizes them once, so that each seed gets its own mix of accesses, and hands them
// to axi_riscv_atomics_main_vseq, which picks each access from them. A test that runs the main
// sequence replaces this class with a derived one whose constraints narrow the knobs. The
// scoreboard and the coverage never read them.
class axi_riscv_atomics_seq_cfg extends uvm_object;
  `uvm_object_utils(axi_riscv_atomics_seq_cfg)

  // Number of accesses in the run, the seven that start every run included
  rand int unsigned num_accesses;

  // Number of harts, each with its own AXI ID
  rand int unsigned num_ids;

  // Number of words that LR and SC use
  rand int unsigned num_lrsc_words;

  // Percentage of the accesses that are an LR or an SC, and of those that are a store. The other
  // accesses are loads.
  rand int unsigned lrsc_pct;
  rand int unsigned store_pct;

  // Percentage of the stores that write the word of an LR still waiting for its SC, when there is
  // one. The SC of that LR then fails.
  rand int unsigned break_pct;

  // Percentage of the LR or SC accesses of a hart with no LR waiting that are an SC. That SC fails.
  rand int unsigned lone_sc_pct;

  constraint num_c {
    num_accesses inside {[7:500]};
    num_ids inside {[1:4]};
    num_lrsc_words inside {[1:MaxLrscWords]};
  }

  constraint pct_c {
    lrsc_pct <= 100;
    store_pct <= 100;
    lrsc_pct + store_pct <= 100;
    break_pct <= 100;
    lone_sc_pct <= 100;
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : axi_riscv_atomics_seq_cfg


function axi_riscv_atomics_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new

function string axi_riscv_atomics_seq_cfg::convert2string();
  return $sformatf({"%0d accesses from %0d IDs on %0d LR/SC words, %0d%% LR or SC, %0d%% stores, ",
                    "%0d%% of the stores on a reserved word, %0d%% of lone LR/SC accesses an SC"},
                   num_accesses, num_ids, num_lrsc_words, lrsc_pct, store_pct, break_pct,
                   lone_sc_pct);
endfunction : convert2string
