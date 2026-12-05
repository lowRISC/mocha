// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Virtual sequence for the chip-level AXI crossbar smoke test
//
// SW checks every value it reads back. In the rest-of-chip window it writes and reads back the
// first and the last doubleword, twice, and the vseq checks that exactly these accesses reached
// the chip port, as the AXI subordinate agent on that port saw them.
class top_chip_dv_axi_xbar_smoke_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_axi_xbar_smoke_vseq)

  // Number of writes, and of reads, that SW makes at each end of the rest-of-chip window
  localparam int unsigned NumPasses = 2;

  // Standard SV/UVM methods
  extern function new(string name = "");
  // Check that SW passed, then check the accesses the rest-of-chip port received
  extern task post_start();
endclass : top_chip_dv_axi_xbar_smoke_vseq


function top_chip_dv_axi_xbar_smoke_vseq::new(string name = "");
  super.new(name);
endfunction : new

task top_chip_dv_axi_xbar_smoke_vseq::post_start();
  bit [63:0]   ends[2] = '{top_pkg::RestOfChipBase,
                           top_pkg::RestOfChipBase + top_pkg::RestOfChipLength - 8};
  // Accesses seen at each end of the window, by end then by direction (0 read, 1 write)
  int unsigned num_seen[2][2];
  axi_mon_item item;

  super.post_start();

  `DV_CHECK_EQ(cfg.sw_test_status_vif.sw_test_status, SwTestStatusPassed, "SW verdict")
  while (p_sequencer.rest_of_chip_axi_fifo.try_get(item)) begin
    axi_dir_e dir      = item.get_dir();
    bit       is_write = dir == AXI_WRITE;

    if (item.get_addr() == ends[0]) begin
      num_seen[0][is_write]++;
    end else if (item.get_addr() == ends[1]) begin
      num_seen[1][is_write]++;
    end else begin
      `uvm_error(`gfn,
                 $sformatf("The rest-of-chip port received a %0s at 0x%0h, which SW never made",
                           dir.name(), item.get_addr()))
    end
  end
  foreach (ends[i]) begin
    `DV_CHECK_EQ(num_seen[i][1], NumPasses, $sformatf("writes at 0x%0h on the rest-of-chip port",
                                                       ends[i]))
    `DV_CHECK_EQ(num_seen[i][0], NumPasses, $sformatf("reads at 0x%0h on the rest-of-chip port",
                                                      ends[i]))
  end
endtask : post_start
