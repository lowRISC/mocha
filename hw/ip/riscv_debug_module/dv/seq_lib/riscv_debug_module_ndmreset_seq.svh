// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Request a non-debug module reset, hold it, release it, read dmstatus once, then wait for
// dmstatus to report the hart reset, which the system acknowledges on the pins after the first
// read
class riscv_debug_module_ndmreset_seq extends riscv_debug_module_debugger_base_seq;
  `uvm_object_utils(riscv_debug_module_ndmreset_seq)

  // Cycles the request is held
  rand int unsigned m_hold;

  // Triggered after the first dmstatus read that follows the release, which the system waits for
  // before it acknowledges the reset
  uvm_event m_released_read;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : riscv_debug_module_ndmreset_seq


function riscv_debug_module_ndmreset_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_ndmreset_seq::body();
  jtag_dmi_reg_block dmi = cfg.jtag_dmi_ral;
  uvm_reg_data_t     data;

  debugger.set_ndmreset(1'b1);
  cfg.clk_rst_vif.wait_clks(m_hold);
  debugger.set_ndmreset(1'b0);
  csr_rd(.ptr(dmi.dmstatus), .value(data));
  m_released_read.trigger();
  `DV_SPINWAIT(
      do begin
        csr_rd(.ptr(dmi.dmstatus), .value(data));
      end while (dv_base_reg_pkg::get_field_val(dmi.dmstatus.allhavereset, data) == 0);,
      "dmstatus.allhavereset never read back as 1 after the ndmreset", StepTimeoutNs)
endtask : body
