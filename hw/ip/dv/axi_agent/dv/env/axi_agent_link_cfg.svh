// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Link endpoints and scoreboard expectations (see tb.sv)

class axi_agent_link_cfg extends uvm_object;
  `uvm_object_utils(axi_agent_link_cfg)

  // Link name used for interfaces in tb.sv
  string m_name = "agent";

  // The number of manager and subordinate ends
  int unsigned m_num_mgrs = 1;
  int unsigned m_num_subs = 1;

  // The address window that the link's traffic uses
  bit [AxiMaxAddrWidth-1:0] m_addr_lo = AxiWinBase;
  bit [AxiMaxAddrWidth-1:0] m_addr_hi = AxiWinBase + AxiWinBytes - 1;

  // Predict read data only when reads cannot overlap writes to the same bytes. Self-test sequences
  // enforce this, and turn prediction off while they make a read overlap a write. The scoreboard
  // takes the value it has when the subordinate end sees each read request.
  bit m_predict_reads = 1'b1;

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Class specific methods

  // Configure the named link
  extern function void configure(string name);
endclass : axi_agent_link_cfg


function axi_agent_link_cfg::new(string name = "");
  super.new(name);
endfunction : new

function void axi_agent_link_cfg::configure(string name);
  m_name = name;
  case (name)
    "agent": begin
    end
    default: begin
      `uvm_fatal(get_name(), $sformatf("There is no link called %0s in tb.sv.", name))
    end
  endcase
endfunction : configure
