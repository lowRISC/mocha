// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// One transfer of the self-test: an axi_transfer_seq that waits until no transfer in flight touches
// its bytes before it starts. Set m_busy before starting it on the manager agent's sequencer.

class axi_agent_transfer_seq extends axi_transfer_seq;
  `uvm_object_utils(axi_agent_transfer_seq)

  // The bytes of the transfers in flight
  axi_agent_busy_bytes m_busy;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : axi_agent_transfer_seq


function axi_agent_transfer_seq::new(string name = "");
  super.new(name);
endfunction : new

task axi_agent_transfer_seq::body();
  m_busy.reserve(m_req);
  super.body();
  m_busy.unreserve(m_req);
endtask : body
