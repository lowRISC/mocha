// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// One transfer of the self-test: an axi_transfer_seq that waits until no transfer in flight touches
// its bytes and the bus is out of reset before it starts. Set m_busy before starting it on the
// manager agent's sequencer.

class axi_agent_transfer_seq extends axi_transfer_seq;
  `uvm_object_utils(axi_agent_transfer_seq)

  // The bytes of the transfers in flight
  axi_agent_busy_bytes m_busy;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods

  // Wait until reset is released and a clock edge has passed since, with the bus still out of reset
  // at that edge. The manager drivers drop an item at once during reset, so a transfer sent then
  // would never reach the bus.
  extern local task wait_ready();
endclass : axi_agent_transfer_seq


function axi_agent_transfer_seq::new(string name = "");
  super.new(name);
endfunction : new

task axi_agent_transfer_seq::body();
  m_busy.reserve(m_req);
  // A reset can start while the reservation waits, so wait for the bus after it
  wait_ready();
  super.body();
  m_busy.unreserve(m_req);
endtask : body

task axi_agent_transfer_seq::wait_ready();
  axi_vif_t vif = p_sequencer.m_vif;

  // Reset is asserted between edges, so check it again at the edge
  do begin
    if (vif.rst_ni !== 1'b1) begin
      wait (vif.rst_ni === 1'b1);
    end
    @(posedge vif.clk_i);
  end while (vif.rst_ni !== 1'b1);
endtask : wait_ready
