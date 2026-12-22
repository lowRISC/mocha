// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Send m_seq_cfg.num_txns random transfers of up to 16 beats in the address window, one after the
// other, shaped by the knobs of the run. The first transfer writes and the last one reads, so that
// every run checks both.

class axi_agent_random_seq extends uvm_sequence;
  `uvm_object_utils(axi_agent_random_seq)
  `uvm_declare_p_sequencer(axi_mgr_sequencer)

  // Knobs of the run
  axi_agent_seq_cfg m_seq_cfg;

  // The address window of the traffic (see axi_agent_env_cfg)
  bit [AxiMaxAddrWidth-1:0] m_addr_lo;
  bit [AxiMaxAddrWidth-1:0] m_addr_hi;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods

  // Return transfer number n of the run, randomized for the bus and shaped by the knobs
  extern local function axi_transfer_seq new_transfer(int unsigned n);
endclass : axi_agent_random_seq


function axi_agent_random_seq::new(string name = "");
  super.new(name);
endfunction : new

task axi_agent_random_seq::body();
  for (int unsigned n = 0; n < m_seq_cfg.num_txns; n++) begin
    axi_transfer_seq xfer = new_transfer(n);

    xfer.start(p_sequencer, this);
  end
endtask : body

function axi_transfer_seq axi_agent_random_seq::new_transfer(int unsigned n);
  axi_transfer_seq xfer = axi_transfer_seq::type_id::create("xfer");
  // Choose the kind of burst first, so that the percentage holds whatever else the constraints
  // allow
  bit to_boundary = $urandom_range(0, 99) < m_seq_cfg.to_boundary_pct;

  xfer.set_bus_properties(p_sequencer.m_vif);
  xfer.m_partial_strb_pct = m_seq_cfg.partial_strb_pct;
  `DV_CHECK_RANDOMIZE_WITH_FATAL(xfer,
      m_write dist {1'b1 := local::m_seq_cfg.write_pct, 1'b0 := 100 - local::m_seq_cfg.write_pct};
      local::n == 0 -> m_write == 1'b1;
      local::n == local::m_seq_cfg.num_txns - 1 -> m_write == 1'b0;
      m_req.m_addr inside {[local::m_addr_lo:local::m_addr_hi]};
      m_req.m_burst == BurstIncr ->
        ((m_req.m_addr >> m_req.m_size) + m_req.m_len + 1) << m_req.m_size <= local::m_addr_hi + 1;
      m_req.m_lock == 1'b0;
      m_req.m_len <= 15;
      !local::m_seq_cfg.allow_fixed -> m_req.m_burst != BurstFixed;
      !local::m_seq_cfg.allow_wrap -> m_req.m_burst != BurstWrap;
      local::to_boundary -> (m_req.m_burst == BurstIncr &&
                             ((((m_req.m_addr >> m_req.m_size) + m_req.m_len + 1) << m_req.m_size) %
                              4096) == 0);)
  return xfer;
endfunction : new_transfer
