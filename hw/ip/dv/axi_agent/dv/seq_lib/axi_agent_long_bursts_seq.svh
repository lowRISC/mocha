// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Write and then read a 17-beat and a 256-beat INCR burst (AMBA AXI H.c A3.4.1) in a random page of
// the address window, using the widest transfers that fit within the page

class axi_agent_long_bursts_seq extends uvm_sequence;
  `uvm_object_utils(axi_agent_long_bursts_seq)
  `uvm_declare_p_sequencer(axi_mgr_sequencer)

  // The bytes of the transfers in flight, shared by every sequence of the run
  axi_agent_busy_bytes m_busy;

  // The address window of the traffic (see axi_agent_env_cfg)
  bit [AxiMaxAddrWidth-1:0] m_addr_lo;
  bit [AxiMaxAddrWidth-1:0] m_addr_hi;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods

  // Return a transfer at addr of len + 1 beats of 2^size bytes, randomized for the bus, that writes
  // if write is set
  extern local function axi_agent_transfer_seq new_transfer(bit                       write,
                                                            bit [AxiMaxAddrWidth-1:0] addr,
                                                            int unsigned              len,
                                                            int unsigned              size);
endclass : axi_agent_long_bursts_seq


function axi_agent_long_bursts_seq::new(string name = "");
  super.new(name);
endfunction : new

task axi_agent_long_bursts_seq::body();
  int unsigned              lens[2] = '{16, 255};
  bit [AxiMaxAddrWidth-1:0] num_pages = (m_addr_hi - m_addr_lo + 1) / 4096;

  foreach (lens[i]) begin
    int unsigned              size = $clog2(p_sequencer.m_vif.w_if.data_width / 8);
    int unsigned              bytes;
    bit [AxiMaxAddrWidth-1:0] addr;
    axi_agent_transfer_seq    wr, rd;

    while (((lens[i] + 1) << size) > 4096) begin
      size--;
    end
    bytes = (lens[i] + 1) << size;
    addr  = m_addr_lo + 4096 * $urandom_range(0, num_pages - 1) +
            ($urandom_range(0, (4096 - bytes) >> size) << size);

    wr = new_transfer(1'b1, addr, lens[i], size);
    wr.start(p_sequencer, this);
    rd = new_transfer(1'b0, addr, lens[i], size);
    rd.start(p_sequencer, this);
  end
endtask : body

function axi_agent_transfer_seq
  axi_agent_long_bursts_seq::new_transfer(bit                       write,
                                          bit [AxiMaxAddrWidth-1:0] addr,
                                          int unsigned              len,
                                          int unsigned              size);
  axi_agent_transfer_seq xfer = axi_agent_transfer_seq::type_id::create(write ? "wr" : "rd");

  xfer.set_bus_properties(p_sequencer.m_vif);
  xfer.m_busy = m_busy;
  `DV_CHECK_RANDOMIZE_WITH_FATAL(xfer,
      m_write == local::write;
      m_req.m_addr == local::addr;
      m_req.m_len == local::len;
      m_req.m_size == local::size;
      m_req.m_burst == BurstIncr;
      m_req.m_lock == 1'b0;)
  return xfer;
endfunction : new_transfer
