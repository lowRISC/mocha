// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Request a resume, wait for dmstatus to acknowledge it, then clear the request (debug spec
// 0.13.2, 3.5). The register model keeps resumereq as written, so clearing it keeps the next
// field write of dmcontrol from requesting a resume again.
class riscv_debug_module_resume_seq extends riscv_debug_module_debugger_base_seq;
  `uvm_object_utils(riscv_debug_module_resume_seq)

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : riscv_debug_module_resume_seq


function riscv_debug_module_resume_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_resume_seq::body();
  jtag_dmi_reg_block dmi = cfg.jtag_dmi_ral;
  uvm_reg_data_t     data;

  debugger.set_resumereq(1'b1);
  `DV_SPINWAIT(
      do begin
        csr_rd(.ptr(dmi.dmstatus), .value(data));
      end while (dv_base_reg_pkg::get_field_val(dmi.dmstatus.allresumeack, data) == 0);,
      "dmstatus.allresumeack never read back as 1 after the resume request", StepTimeoutNs)
  debugger.set_resumereq(1'b0);
endtask : body
