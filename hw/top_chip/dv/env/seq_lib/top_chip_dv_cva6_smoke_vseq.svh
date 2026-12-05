// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Virtual sequence for the chip-level CVA6 smoke test
//
// SW checks the SRAM, the traps and its own stores. The vseq gives SW the value it stores to
// dram_word, and once SW has passed, it reads dram_word through the DRAM backdoor. The D-cache
// writes back, so the value is only there if SW pushed the line out to the DRAM port.
class top_chip_dv_cva6_smoke_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_cva6_smoke_vseq)

  // Value written to the dram_store_value SW symbol, which SW stores to dram_word. dram_word starts
  // at 0, so the value must differ from it.
  protected rand bit [63:0] dram_store_value;

  constraint dram_store_value_c {
    dram_store_value != '0;
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
  // Check that SW passed and that its store to dram_word has reached DRAM
  extern task post_start();

  // Methods extending base methods from top_chip_dv_base_vseq
  extern virtual task dut_init(string reset_kind = "HARD");
endclass : top_chip_dv_cva6_smoke_vseq


function top_chip_dv_cva6_smoke_vseq::new(string name = "");
  super.new(name);
endfunction : new

task top_chip_dv_cva6_smoke_vseq::post_start();
  bit [7:0]  bytes[] = new[8];
  bit [63:0] dram_word;

  super.post_start();

  `DV_CHECK_EQ(cfg.sw_test_status_vif.sw_test_status, SwTestStatusPassed, "SW verdict")
  sw_symbol_backdoor_read("dram_word", bytes);
  foreach (bytes[i]) begin
    dram_word[i * 8 +: 8] = bytes[i];
  end
  `DV_CHECK_EQ(dram_word, dram_store_value, "dram_word in DRAM once SW has passed")
endtask : post_start

task top_chip_dv_cva6_smoke_vseq::dut_init(string reset_kind = "HARD");
  bit [7:0] bytes[] = new[8];

  super.dut_init(reset_kind);

  foreach (bytes[i]) begin
    bytes[i] = dram_store_value[i * 8 +: 8];
  end
  sw_symbol_backdoor_overwrite("dram_store_value", bytes);
endtask : dut_init
