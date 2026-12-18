// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// One access of the hart to the debug memory: a read or a write of 1 << m_size bytes at m_offset,
// on the manager agent of the device port. m_rdata holds the bytes read, the byte at the offset
// least significant.
class riscv_debug_module_hart_access_seq extends uvm_sequence;
  `uvm_object_utils(riscv_debug_module_hart_access_seq)

  riscv_debug_module_env_cfg cfg;
  axi_mgr_sequencer          m_hart_sqr;

  bit        m_is_read;
  bit [11:0] m_offset;
  bit [2:0]  m_size;
  bit [63:0] m_wdata;
  bit [63:0] m_rdata;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : riscv_debug_module_hart_access_seq


function riscv_debug_module_hart_access_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_hart_access_seq::body();
  bit [63:0] addr = cfg.m_dm_base_addr + m_offset;

  if (m_is_read) begin
    axi_single_read_seq rd = axi_single_read_seq::type_id::create("rd");

    rd.set_bus_properties(m_hart_sqr.m_vif);
    `DV_CHECK_RANDOMIZE_WITH_FATAL(rd,
        m_req.m_addr == local::addr;
        m_req.m_size == local::m_size;
        m_req.m_burst == BurstIncr;
        m_req.m_lock == 1'b0;)
    rd.start(m_hart_sqr, this);
    m_rdata = rd.m_responses[0].m_rdata;
  end else begin
    axi_single_write_seq wr = axi_single_write_seq::type_id::create("wr");

    wr.set_bus_properties(m_hart_sqr.m_vif);
    `DV_CHECK_RANDOMIZE_WITH_FATAL(wr,
        m_req.m_addr == local::addr;
        m_req.m_size == local::m_size;
        m_req.m_burst == BurstIncr;
        m_req.m_lock == 1'b0;
        m_wdata == local::m_wdata;)
    wr.start(m_hart_sqr, this);
  end
endtask : body
