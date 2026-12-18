// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The hart takes a halt request: it waits for debug_req_o and fetches the halt entry of the debug
// ROM. riscv_debug_module_hart_resume_seq then runs the loop of the ROM.
class riscv_debug_module_hart_halt_seq extends uvm_sequence;
  `uvm_object_utils(riscv_debug_module_hart_halt_seq)

  riscv_debug_module_env_cfg cfg;
  axi_mgr_sequencer          m_hart_sqr;

  // Cycles between the request and the fetch
  rand int unsigned m_delay;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : riscv_debug_module_hart_halt_seq


function riscv_debug_module_hart_halt_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_hart_halt_seq::body();
  riscv_debug_module_hart_access_seq access;

  `DV_SPINWAIT(wait (cfg.pins_vif.pins[PinDebugReqO]);, "debug_req_o never rose", StepTimeoutNs)
  cfg.clk_rst_vif.wait_clks(m_delay);

  access            = riscv_debug_module_hart_access_seq::type_id::create("access");
  access.cfg        = cfg;
  access.m_hart_sqr = m_hart_sqr;
  `DV_CHECK_RANDOMIZE_FATAL(access)
  access.m_is_read  = 1'b1;
  access.m_offset   = RomOffset;
  access.m_size     = 3;
  access.start(null, this);
endtask : body
