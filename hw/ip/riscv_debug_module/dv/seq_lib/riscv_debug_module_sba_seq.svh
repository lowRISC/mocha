// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// One system bus access: a write of m_wdata, or a read triggered by the write of the address, of
// 1 << m_size bytes at m_addr, aligned to its size. The debugger reads sbbusy clear before it
// writes sbcs (debug spec 0.13.2, 3.12.18), waits for the access to complete and reads the data
// back, and the scoreboard checks it.
class riscv_debug_module_sba_seq extends riscv_debug_module_debugger_base_seq;
  `uvm_object_utils(riscv_debug_module_sba_seq)

  rand bit               m_is_read;
  rand sba_access_size_e m_size;
  rand bit [31:0]        m_addr;
  rand bit [31:0]        m_wdata;

  constraint aligned_c {
    (m_addr & ((1 << m_size) - 1)) == 0;
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : riscv_debug_module_sba_seq


function riscv_debug_module_sba_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_sba_seq::body();
  jtag_dmi_reg_block dmi = cfg.jtag_dmi_ral;
  sba_access_item    req = sba_access_item::type_id::create("req");
  uvm_reg_data_t     data;

  `DV_SPINWAIT(
      do begin
        csr_rd(.ptr(dmi.sbcs), .value(data));
      end while (dv_base_reg_pkg::get_field_val(dmi.sbcs.sbbusy, data));,
      "sbcs.sbbusy never read back as 0 before the access", StepTimeoutNs)
  req.bus_op        = m_is_read ? BusOpRead : BusOpWrite;
  req.size          = m_size;
  req.addr          = m_addr;
  req.readonaddr    = 1'b1;
  req.readondata    = 1'b0;
  req.autoincrement = 0;
  req.wdata         = '{m_wdata};
  debugger.sba_access(req);
endtask : body
