// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Check the testbench backdoor into the ROM, the AXI SRAM and the DRAM model against AXI accesses
//
// Needs the axi_driver_to_cva6_bridge build mode. In the SRAM and the DRAM, write a different word
// through the backdoor at each of a few offsets, the first and the last word included, then read
// them all through the AXI agent that replaces CVA6. Then do the same the other way round. In the
// ROM, compare words read through the AXI agent with the words the backdoor descrambles from the
// loaded image.
//
// There is no software image, so the test ends when body() does.
class top_chip_dv_mem_bkdr_access_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_mem_bkdr_access_vseq)

  // Number of random offsets checked in each memory, besides its first and last word
  localparam int unsigned NumRandOffsets = 6;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods

  // Check the backdoor of a read-write memory both ways
  //
  //    mem:       The memory, ChipMemSRAM or ChipMemDRAM
  //    base_addr: Address of the memory on the AXI crossbar
  //    size:      Bytes of the memory that the AXI crossbar reaches
  extern local task check_rw_mem(chip_mem_e mem, bit [63:0] base_addr, longint unsigned size);

  // Check the backdoor of the ROM against bus reads
  //
  // Only the words below the digest at the top of the ROM are checked. rom_ctrl stores the digest
  // without scrambling, so a bus read of it does not return the stored value.
  extern local task check_rom();

  // Pick the word offsets to check in a memory: the first word, the last word and NumRandOffsets
  // other random words, all different
  //
  //    size:    Bytes of the memory
  //    offsets: The offsets picked
  extern local function void pick_offsets(longint unsigned size,
                                          output longint unsigned offsets[$]);

  // Return as many random words as offsets, all different, so that a word written at the wrong
  // offset cannot read back as the expected one
  extern local function void pick_words(int unsigned num, output axi_word_t words[]);
endclass : top_chip_dv_mem_bkdr_access_vseq


function top_chip_dv_mem_bkdr_access_vseq::new(string name = "");
  super.new(name);
  do_wait_for_sw_test_done = 1'b0;
  // No SW runs to enter the test
  do_uart_tx_log = 1'b0;
endfunction : new

task top_chip_dv_mem_bkdr_access_vseq::body();
  super.body();
  wait_cva6_axi_ready();

  check_rw_mem(ChipMemSRAM, top_pkg::SRAMBase, top_pkg::SRAMLength);
  check_rw_mem(ChipMemDRAM, top_pkg::DRAMBase, top_pkg::DRAMUsableLength);
  check_rom();
endtask : body

task top_chip_dv_mem_bkdr_access_vseq::check_rw_mem(chip_mem_e       mem,
                                                    bit [63:0]       base_addr,
                                                    longint unsigned size);
  mem_bkdr_util    bkdr = p_sequencer.mem_bkdr_util_h[mem];
  longint unsigned offsets[$];
  axi_word_t       words[];

  pick_offsets(size, offsets);

  `uvm_info(`gfn, $sformatf("Writing %0d words of %0s through the backdoor", offsets.size(),
                            mem.name()),
            UVM_LOW)
  pick_words(offsets.size(), words);
  foreach (offsets[i]) begin
    bkdr.write64(offsets[i], words[i]);
  end
  foreach (offsets[i]) begin
    axi_word_t data;
    cva6_axi_read_word(base_addr + offsets[i], data);
    `DV_CHECK_EQ(data, words[i],
                 $sformatf("AXI read of the %0s word at offset 0x%0h written through the backdoor",
                           mem.name(), offsets[i]))
  end

  `uvm_info(`gfn, $sformatf("Writing %0d words of %0s through the AXI agent", offsets.size(),
                            mem.name()),
            UVM_LOW)
  pick_words(offsets.size(), words);
  foreach (offsets[i]) begin
    cva6_axi_write_word(base_addr + offsets[i], words[i]);
  end
  foreach (offsets[i]) begin
    `DV_CHECK_EQ(bkdr.read64(offsets[i]), words[i],
                 $sformatf("Backdoor read of the %0s word at offset 0x%0h written by the AXI agent",
                           mem.name(), offsets[i]))
  end
endtask : check_rw_mem

task top_chip_dv_mem_bkdr_access_vseq::check_rom();
  rom_ctrl_bkdr_util rom;
  longint unsigned   offsets[$];

  `downcast(rom, p_sequencer.mem_bkdr_util_h[ChipMemROM])

  // u_rom_isolate stalls bus reads of the ROM until pwrmgr enables fetches, which it does once
  // rom_ctrl has checked the ROM
  `DV_WAIT(cfg.rom_check_vif.fetch_en_i == lc_ctrl_pkg::On, "pwrmgr never enabled ROM fetches")

  pick_offsets(top_pkg::RomCtrlMemLength - rom_ctrl_bkdr_util_pkg::ROM_DIGEST_BYTES, offsets);
  `uvm_info(`gfn, $sformatf("Reading %0d words of the ROM", offsets.size()), UVM_LOW)
  foreach (offsets[i]) begin
    axi_word_t act_data;
    axi_word_t exp_data;

    // A ROM word is 32 bits wide, so one AXI word holds two of them
    exp_data[31:0]  = rom.rom_encrypt_read32(offsets[i], rom.m_key, rom.m_nonce, 1'b1);
    exp_data[63:32] = rom.rom_encrypt_read32(offsets[i] + 4, rom.m_key, rom.m_nonce, 1'b1);
    cva6_axi_read_word(top_pkg::RomCtrlMemBase + offsets[i], act_data);
    `DV_CHECK_EQ(act_data, exp_data, $sformatf("AXI read of the ROM at offset 0x%0h", offsets[i]))
  end
endtask : check_rom

function void top_chip_dv_mem_bkdr_access_vseq::
  pick_offsets(longint unsigned size, output longint unsigned offsets[$]);
  offsets = {0, size - top_pkg::AxiStrbWidth};
  while (offsets.size() < NumRandOffsets + 2) begin
    longint unsigned offset;
    `DV_CHECK_STD_RANDOMIZE_WITH_FATAL(offset,
                                       offset < size;
                                       offset % top_pkg::AxiStrbWidth == 0;)
    if (!(offset inside {offsets})) begin
      offsets.push_back(offset);
    end
  end
endfunction : pick_offsets

function void top_chip_dv_mem_bkdr_access_vseq::pick_words(int unsigned num,
                                                           output axi_word_t words[]);
  words = new[num];
  `DV_CHECK_STD_RANDOMIZE_WITH_FATAL(words, unique {words};)
endfunction : pick_words
