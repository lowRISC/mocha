// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs that shape the stimulus of a whole run. axi_to_tlul_main_test creates them through the
// factory, randomizes them once, so that each seed gets its own mix of bursts, and hands them to
// axi_to_tlul_main_vseq, which picks each burst from them. A test that runs the main sequence
// replaces this class with a derived one whose constraints narrow the knobs. The scoreboard and the
// coverage never read them.
class axi_to_tlul_seq_cfg extends uvm_object;
  `uvm_object_utils(axi_to_tlul_seq_cfg)

  // The number of bursts in the run
  rand int unsigned num_bursts;

  // Percentage of the bursts that are writes. The others are reads.
  rand int unsigned write_pct;

  // Percentage of the bursts that are FIXED, and of those that are WRAP. The others are INCR.
  rand int unsigned fixed_pct;
  rand int unsigned wrap_pct;

  // Percentage of the bursts with a single beat, which CVA6 sends for its uncached accesses
  rand int unsigned single_pct;

  // The largest AxLEN of an INCR burst. FIXED and WRAP bursts take at most 16 beats (AMBA AXI H.c
  // A3.4.1).
  rand int unsigned max_incr_len;

  // Percentage of the write beats with random strobes. The others strobe every byte they carry.
  rand int unsigned partial_strb_pct;

  // instr_type_i of the DUT for the whole run. top_chip_system ties it to MuBi4True on the ROM
  // converter and to MuBi4False on the peripheral one.
  rand prim_mubi_pkg::mubi4_t instr_type;

  constraint num_c {
    num_bursts inside {[1:1000]};
    max_incr_len <= 255;
  }

  constraint pct_c {
    write_pct <= 100;
    fixed_pct <= 100;
    wrap_pct <= 100;
    fixed_pct + wrap_pct <= 100;
    partial_strb_pct <= 100;
    single_pct <= 100;
  }

  constraint instr_type_c {
    instr_type inside {prim_mubi_pkg::MuBi4True, prim_mubi_pkg::MuBi4False};
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : axi_to_tlul_seq_cfg


function axi_to_tlul_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new

function string axi_to_tlul_seq_cfg::convert2string();
  return $sformatf({"%0d bursts, %0d%% writes, %0d%% FIXED, %0d%% WRAP, %0d%% single-beat, ",
                    "INCR up to %0d beats, %0d%% of the write beats with random strobes, ",
                    "instr_type 0x%0h"},
                   num_bursts, write_pct, fixed_pct, wrap_pct, single_pct, max_incr_len + 1,
                   partial_strb_pct, instr_type);
endfunction : convert2string
