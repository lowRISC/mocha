// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Request a halt, wait for dmstatus to report the hart halted, then clear the request (debug spec
// 0.13.2, 3.5)
class riscv_debug_module_halt_seq extends riscv_debug_module_debugger_base_seq;
  `uvm_object_utils(riscv_debug_module_halt_seq)

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : riscv_debug_module_halt_seq


function riscv_debug_module_halt_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_halt_seq::body();
  jtag_dmi_reg_block dmi = cfg.jtag_dmi_ral;
  uvm_reg_data_t     data;

  debugger.set_haltreq(1'b1);
  `DV_SPINWAIT(
      do begin
        csr_rd(.ptr(dmi.dmstatus), .value(data));
      end while (dv_base_reg_pkg::get_field_val(dmi.dmstatus.allhalted, data) == 0);,
      "dmstatus.allhalted never read back as 1 after the halt request", StepTimeoutNs)
  debugger.set_haltreq(1'b0);
  // The hart stays halted once the request is cleared (3.5)
  csr_rd(.ptr(dmi.dmstatus), .value(data));
endtask : body
