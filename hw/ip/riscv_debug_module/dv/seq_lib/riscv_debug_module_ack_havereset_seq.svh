// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Read dmstatus, acknowledge the reset of the hart, then read dmstatus again: havereset is sticky
// until the acknowledgement (3.2), so both reads check it
class riscv_debug_module_ack_havereset_seq extends riscv_debug_module_debugger_base_seq;
  `uvm_object_utils(riscv_debug_module_ack_havereset_seq)

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : riscv_debug_module_ack_havereset_seq


function riscv_debug_module_ack_havereset_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_ack_havereset_seq::body();
  jtag_dmi_reg_block dmi = cfg.jtag_dmi_ral;
  uvm_reg_data_t     data;

  csr_rd(.ptr(dmi.dmstatus), .value(data));
  csr_wr(.ptr(dmi.dmcontrol.ackhavereset), .value(1'b1));
  csr_rd(.ptr(dmi.dmstatus), .value(data));
endtask : body
