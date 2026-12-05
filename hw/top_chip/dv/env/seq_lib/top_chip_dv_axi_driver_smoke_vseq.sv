// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Basic smoke test which checks that the AXI driver replacing the CVA6 can write to and read back
// from a module on the xbar. There is no CPU, so the test ends when body() does rather than on a
// SW test status. The ROM is still loaded so rom_ctrl's boot-time check reads defined data.

class top_chip_dv_axi_driver_smoke_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_axi_driver_smoke_vseq)

  rand int unsigned num_words;
  // SRAM-relative byte offset of the first word.
  rand bit [63:0] base_offset;

  constraint num_words_c {
    num_words inside {[4:16]};
  }

  constraint base_offset_c {
    base_offset % top_pkg::AxiStrbWidth == 0;
    base_offset inside {[0 : top_pkg::SRAMLength - top_pkg::AxiStrbWidth * num_words]};
  }

  // Standard SV/UVM methods
  extern function new(string name="");
  extern task body();
endclass : top_chip_dv_axi_driver_smoke_vseq

function top_chip_dv_axi_driver_smoke_vseq::new(string name = "");
  super.new(name);
  do_wait_for_sw_test_done = 1'b0;
  // No SW runs to enter the test
  do_uart_tx_log = 1'b0;
endfunction : new

task top_chip_dv_axi_driver_smoke_vseq::body();
  axi_word_t exp_data[];

  super.body();
  wait_cva6_axi_ready();

  // Write random words to SRAM, then read them back and check them.
  `uvm_info(`gfn, $sformatf("Writing %0d words to SRAM at offset 0x%0h", num_words, base_offset),
            UVM_LOW)
  exp_data = new[num_words];
  foreach (exp_data[i]) begin
    axi_word_t data;
    `DV_CHECK_STD_RANDOMIZE_FATAL(data)
    exp_data[i] = data;
    cva6_axi_write_word(top_pkg::SRAMBase + base_offset + top_pkg::AxiStrbWidth * i, exp_data[i]);
  end

  foreach (exp_data[i]) begin
    bit [63:0] addr = top_pkg::SRAMBase + base_offset + top_pkg::AxiStrbWidth * i;
    axi_word_t act_data;
    cva6_axi_read_word(addr, act_data);
    `DV_CHECK_EQ(act_data, exp_data[i], $sformatf("read back from 0x%0h", addr))
  end
endtask : body

