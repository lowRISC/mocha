// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Read IDCODE and dtmcs, the first scans of a debugger on the TAP
class riscv_debug_module_dtm_read_seq extends riscv_debug_module_debugger_base_seq;
  `uvm_object_utils(riscv_debug_module_dtm_read_seq)

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : riscv_debug_module_dtm_read_seq


function riscv_debug_module_dtm_read_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_dtm_read_seq::body();
  jtag_dtm_reg_block dtm = cfg.m_jtag_agent_cfg.jtag_dtm_ral;
  uvm_reg_data_t     data;

  csr_rd(.ptr(dtm.idcode), .value(data));
  csr_rd(.ptr(dtm.dtmcs), .value(data));
endtask : body
