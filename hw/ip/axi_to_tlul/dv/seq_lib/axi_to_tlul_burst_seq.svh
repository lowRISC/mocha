// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Send one burst on the AXI port of the DUT, picked from the knobs of the run, and wait for its
// response: a read or a write, FIXED, INCR or WRAP, of any size, sometimes exclusive, on bytes
// that a 32-bit TL-UL address reaches, as Device Non-bufferable memory (AMBA AXI H.c A4.4). The AXI
// agent sends no atomic transaction. The sequence checks nothing: the scoreboard does.
class axi_to_tlul_burst_seq extends uvm_sequence;
  `uvm_object_utils(axi_to_tlul_burst_seq)

  // Knobs of the run, set before start()
  axi_to_tlul_seq_cfg m_seq_cfg;

  // Sequencer of the manager agent on the AXI port of the DUT, set before start()
  axi_mgr_sequencer m_mgr_sqr;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : axi_to_tlul_burst_seq


function axi_to_tlul_burst_seq::new(string name = "");
  super.new(name);
endfunction : new

task axi_to_tlul_burst_seq::body();
  axi_transfer_seq xfer     = axi_transfer_seq::type_id::create("xfer");
  int unsigned     incr_pct = 100 - m_seq_cfg.fixed_pct - m_seq_cfg.wrap_pct;
  bit              single   = ($urandom_range(99) < m_seq_cfg.single_pct);

  xfer.set_bus_properties(m_mgr_sqr.m_vif);
  xfer.m_addr_width       = TlAddrWidth;
  xfer.m_partial_strb_pct = m_seq_cfg.partial_strb_pct;
  `DV_CHECK_RANDOMIZE_WITH_FATAL(xfer,
    m_write dist {1'b1 := local::m_seq_cfg.write_pct, 1'b0 := 100 - local::m_seq_cfg.write_pct};
    m_req.m_burst dist {BurstFixed := local::m_seq_cfg.fixed_pct,
                        BurstWrap  := local::m_seq_cfg.wrap_pct,
                        BurstIncr  := local::incr_pct};
    (m_req.m_burst == BurstIncr) -> (m_req.m_len <= local::m_seq_cfg.max_incr_len);
    local::single -> (m_req.m_len == 0);
    m_req.m_cache == 4'b0000;)
  // TODO(#947): give exclusive writes random strobes too once a write with no strobe set gets OKAY
  if (xfer.m_write && xfer.m_req.m_lock) begin
    xfer.m_partial_strb_pct = 0;
  end
  xfer.start(m_mgr_sqr, this);
endtask : body
