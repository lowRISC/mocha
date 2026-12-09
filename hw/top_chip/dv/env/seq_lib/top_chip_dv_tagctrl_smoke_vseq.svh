// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Virtual sequence for the chip-level tag controller smoke tests
//
// SW writes and reads back DRAM, then runs a fence, on which CVA6 writes the dirty lines of its
// D-cache back. Once SW has passed, read through the backdoor the memory model on the chip DRAM
// port, behind the tag controller, and check that it holds the last value SW wrote to each location
// in sw/device/tests/tag_controller/smoketest.c. The 32 KiB write-back D-cache of every build but
// Verilator can hold all of these writes, so a SW pass alone does not show that any of them went
// through the tag controller.
class top_chip_dv_tagctrl_smoke_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_tagctrl_smoke_vseq)

  // Offset from the start of DRAM of the window that SW writes as scratch memory, past its image
  localparam int unsigned ScratchOffset = 32'h0010_0000;

  // Doublewords that rapid_write_test writes from the start of the scratch window
  localparam bit [63:0] RapidData[8] = '{64'hB037_47F3_59AB_BCFE, 64'h0A19_7F00_71E0_28A1,
                                         64'h2F8A_98EB_DE49_CBE5, 64'h4941_BC77_DFF9_5D5B,
                                         64'hF377_81A1_BC0B_12E5, 64'h5FA5_C302_A0F3_B761,
                                         64'hE18D_4B4F_BDA0_5B40, 64'h0E91_8F4F_7B4F_4F31};

  // Number of doublewords that sparse_write_test writes, from the start of DRAM
  localparam int unsigned SparseWrites = 150;
  // Distance in bytes between two of these doublewords
  localparam int unsigned SparseStride = 887_759 * 8;
  // Value of each of these doublewords
  localparam bit [63:0] SparseData = 64'h55AA_15CF_EEBB_0033;

  // Standard SV/UVM methods
  extern function new(string name = "");
  // Once SW has passed, check its writes in DRAM
  extern task post_start();

  // Class specific methods

  // Check that each location SW wrote holds in DRAM the last value SW wrote there
  extern local function void check_dram_writes();
  // Check that the size bytes of DRAM from offset hold exp, read through the backdoor
  //
  //    offset: Byte offset from the start of DRAM
  //    size:   Number of bytes to compare, at most 8
  //    exp:    Expected value, in its size low bytes
  extern local function void check_dram(int unsigned offset, int unsigned size, bit [63:0] exp);
endclass : top_chip_dv_tagctrl_smoke_vseq


function top_chip_dv_tagctrl_smoke_vseq::new(string name = "");
  super.new(name);
endfunction : new

task top_chip_dv_tagctrl_smoke_vseq::post_start();
  super.post_start();

  if (cfg.sw_test_status_vif.sw_test_status == SwTestStatusPassed) begin
    check_dram_writes();
  end
endtask : post_start

function void top_chip_dv_tagctrl_smoke_vseq::check_dram_writes();
  // data_readback_test: a 32-bit write to the highest word, then an 8-bit write to its top byte.
  // sparse_write_test overwrites its write to the lowest address, and rapid_write_test its three
  // writes to the scratch window.
  check_dram(32'h3F7F_FFFC, 4, 64'hA5AA_11EE);
  // rapid_write_test
  foreach (RapidData[i]) begin
    check_dram(ScratchOffset + i * 8, 8, RapidData[i]);
  end
  // partial_write_test: a doubleword, then a 32-, 16- or 8-bit write into it
  check_dram(ScratchOffset + 104, 8, 64'hFFEE_55AA_3348_02BD);
  check_dram(ScratchOffset + 152, 8, 64'hF74A_1BA9_CDAE_55AA);
  check_dram(ScratchOffset + 416, 8, 64'hD2BE_40DE_A545_E33D);
  for (int unsigned i = 0; i < SparseWrites; i++) begin
    check_dram(i * SparseStride, 8, SparseData);
  end
  `uvm_info(`gfn, "Checked the last value SW wrote to each location of DRAM", UVM_LOW)
endfunction : check_dram_writes

function void top_chip_dv_tagctrl_smoke_vseq::check_dram(int unsigned offset,
                                                         int unsigned size,
                                                         bit [63:0] exp);
  logic [63:0] act = '0;

  for (int unsigned i = 0; i < size; i++) begin
    mem_bkdr_read8(ChipMemDRAM, offset + i, act[i * 8 +: 8]);
  end
  if (act !== exp) begin
    `uvm_error(`gfn,
               $sformatf("DRAM at offset 0x%0h holds 0x%0h, not the 0x%0h SW last wrote there",
                         offset, act, exp))
  end
endfunction : check_dram
