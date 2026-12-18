// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// A step of the debugger: one operation over the DTM and DMI register models, which carry it
// through the JTAG agent. The caller hands it the debugger of the session.
class riscv_debug_module_debugger_base_seq extends uvm_sequence;
  `uvm_object_utils(riscv_debug_module_debugger_base_seq)

  riscv_debug_module_env_cfg cfg;

  // The debugger of the session, with its register models
  jtag_rv_debugger debugger;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task pre_start();
endclass : riscv_debug_module_debugger_base_seq


function riscv_debug_module_debugger_base_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_debugger_base_seq::pre_start();
  super.pre_start();
  if (cfg == null || debugger == null) begin
    `uvm_fatal(`gfn, "Handles not set: the caller must set cfg and debugger before start()")
  end
endtask : pre_start
