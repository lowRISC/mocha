// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Send one access on the subordinate port of the DUT and wait for its response: a load or a store
// as a plain INCR burst, an LR as an exclusive read and an SC as an exclusive write, with random
// write data. Every access carries the same AxCACHE, AxPROT and AxREGION, so an SC repeats the
// attributes of its LR (AMBA AXI H.c A7.2.4). It checks nothing: the scoreboard does.
class axi_riscv_atomics_access_seq extends uvm_sequence;
  `uvm_object_utils(axi_riscv_atomics_access_seq)

  // The access, set before start()
  axi_riscv_atomics_seq_item m_item;

  // Sequencer of the manager agent on the subordinate port of the DUT, set before start()
  axi_mgr_sequencer m_mgr_sqr;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : axi_riscv_atomics_access_seq


function axi_riscv_atomics_access_seq::new(string name = "");
  super.new(name);
endfunction : new

task axi_riscv_atomics_access_seq::body();
  axi_transfer_seq xfer = axi_transfer_seq::type_id::create("xfer");

  xfer.set_bus_properties(m_mgr_sqr.m_vif);
  `DV_CHECK_RANDOMIZE_WITH_FATAL(xfer,
    m_write == (local::m_item.m_kind inside {AccessStore, AccessSc});
    m_req.m_lock == (local::m_item.m_kind inside {AccessLr, AccessSc});
    m_req.m_id == local::m_item.m_id;
    m_req.m_addr == local::m_item.m_addr;
    m_req.m_size == local::m_item.m_size;
    m_req.m_len == local::m_item.m_len;
    m_req.m_burst == BurstIncr;
    m_req.m_cache == 4'b0000;
    m_req.m_prot == 3'b000;
    m_req.m_region == 4'h0;)
  xfer.start(m_mgr_sqr, this);
endtask : body
