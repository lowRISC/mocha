// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The hart runs the loop of the debug ROM once halted: it writes HALTED with its id, reads its
// flags byte for a go, reads it again for a resume, and loops. On a resume it fetches the resume
// entry of the ROM and writes RESUMING with its id (debug_rom/debug_rom.S). A go is a V2 case.
class riscv_debug_module_hart_resume_seq extends uvm_sequence;
  `uvm_object_utils(riscv_debug_module_hart_resume_seq)

  riscv_debug_module_env_cfg cfg;
  axi_mgr_sequencer          m_hart_sqr;

  // Cycles between two rounds of the loop
  rand int unsigned m_delay;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods

  // Run one access of the hart on the device port
  extern local task access(bit is_read, bit [11:0] offset, bit [2:0] size,
                           output bit [63:0] rdata);
endclass : riscv_debug_module_hart_resume_seq


function riscv_debug_module_hart_resume_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_hart_resume_seq::body();
  bit [63:0] rdata;

  `DV_SPINWAIT(
      do begin
        access(1'b0, HaltedOffset, 2, rdata);
        // The ROM reads go first, then resume
        access(1'b1, FlagsOffset, 0, rdata);
        access(1'b1, FlagsOffset, 0, rdata);
        cfg.clk_rst_vif.wait_clks(m_delay);
      end while (!rdata[FlagResume]);,
      "the flags byte never reported a resume", StepTimeoutNs)
  access(1'b1, RomResumeOffset, 3, rdata);
  access(1'b0, ResumingOffset, 2, rdata);
endtask : body

task riscv_debug_module_hart_resume_seq::access(bit is_read, bit [11:0] offset, bit [2:0] size,
                                                output bit [63:0] rdata);
  riscv_debug_module_hart_access_seq access;

  access            = riscv_debug_module_hart_access_seq::type_id::create("access");
  access.cfg        = cfg;
  access.m_hart_sqr = m_hart_sqr;
  `DV_CHECK_RANDOMIZE_FATAL(access)
  access.m_is_read  = is_read;
  access.m_offset   = offset;
  access.m_size     = size;
  access.m_wdata    = 0;
  access.start(null, this);
  rdata = access.m_rdata;
endtask : access
