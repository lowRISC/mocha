// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Set dmactive, wait for it to read back, then read what a debugger reads first: dmstatus,
// hartinfo, abstractcs and sbcs
class riscv_debug_module_dm_activate_seq extends riscv_debug_module_debugger_base_seq;
  `uvm_object_utils(riscv_debug_module_dm_activate_seq)

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : riscv_debug_module_dm_activate_seq


function riscv_debug_module_dm_activate_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_dm_activate_seq::body();
  jtag_dmi_reg_block dmi = cfg.jtag_dmi_ral;
  uvm_reg_data_t     data;

  debugger.set_dmactive(1'b1);
  `DV_SPINWAIT(
      do begin
        csr_rd(.ptr(dmi.dmcontrol), .value(data));
      end while (dv_base_reg_pkg::get_field_val(dmi.dmcontrol.dmactive, data) == 0);,
      "dmcontrol.dmactive never read back as 1", StepTimeoutNs)
  csr_rd(.ptr(dmi.dmstatus), .value(data));
  csr_rd(.ptr(dmi.hartinfo), .value(data));
  csr_rd(.ptr(dmi.abstractcs), .value(data));
  csr_rd(.ptr(dmi.sbcs), .value(data));
endtask : body
