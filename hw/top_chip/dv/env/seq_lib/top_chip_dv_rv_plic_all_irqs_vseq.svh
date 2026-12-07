// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Virtual sequence for the PLIC interrupt routing test
//
// SW walks the PLIC sources itself. The vseq drives ethernet_irq_i in place of the Ethernet MAC:
// SW asks for each level in a DV log message that also gives the address of a word in SRAM, and the
// vseq drives the level, then writes it to that word through the SRAM backdoor for SW to see.
class top_chip_dv_rv_plic_all_irqs_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_rv_plic_all_irqs_vseq)

  // Format of the DV log message in which SW asks for a level of ethernet_irq_i
  localparam string EthernetIrqReqFmt = "Drive ethernet_irq_i to %d, then write it to 0x%h";

  // Number of times SW has asked for each level of ethernet_irq_i
  protected int unsigned num_ethernet_irq_reqs[2];

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
  // Check that a SW pass came with one raise and one lower of ethernet_irq_i, and that the line is
  // low again
  extern task post_start();

  // Class specific methods

  // Serve each request SW makes for a level of ethernet_irq_i
  extern local task serve_ethernet_irq_reqs();
endclass : top_chip_dv_rv_plic_all_irqs_vseq


function top_chip_dv_rv_plic_all_irqs_vseq::new(string name = "");
  super.new(name);
endfunction : new

task top_chip_dv_rv_plic_all_irqs_vseq::body();
  super.body();

  fork
    serve_ethernet_irq_reqs();
  join_none
endtask : body

task top_chip_dv_rv_plic_all_irqs_vseq::post_start();
  super.post_start();

  if (cfg.sw_test_status_vif.sw_test_status == SwTestStatusPassed) begin
    `DV_CHECK_EQ(num_ethernet_irq_reqs[1], 1, "SW requests to raise ethernet_irq_i")
    `DV_CHECK_EQ(num_ethernet_irq_reqs[0], 1, "SW requests to lower ethernet_irq_i")
    `DV_CHECK_EQ(cfg.ethernet_irq_vif.sample_pin(), 1'b0, "ethernet_irq_i at the end of the test")
  end
endtask : post_start

task top_chip_dv_rv_plic_all_irqs_vseq::serve_ethernet_irq_reqs();
  forever begin
    int unsigned level;
    bit [63:0]   addr;

    @(cfg.sw_logger_vif.printed_log_event);
    if ($sscanf(printed_sw_log(), EthernetIrqReqFmt, level, addr) == 2) begin
      `uvm_info(`gfn, $sformatf("Driving ethernet_irq_i to %0d", level), UVM_LOW)
      `DV_CHECK_FATAL(level inside {0, 1}, $sformatf("Requested level %0d", level))
      `DV_CHECK_FATAL(addr - top_pkg::SRAMBase < top_pkg::SRAMLength,
                      $sformatf("Level word at 0x%0h is not in SRAM", addr))
      cfg.ethernet_irq_vif.drive_pin(.val(level));
      p_sequencer.mem_bkdr_util_h[ChipMemSRAM].write64(addr - top_pkg::SRAMBase, level);
      num_ethernet_irq_reqs[level]++;
    end
  end
endtask : serve_ethernet_irq_reqs
