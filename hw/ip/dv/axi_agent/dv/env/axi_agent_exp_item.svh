// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// What the predictor expects of one transaction completed at the subordinate. The scoreboard
// compares it with what the subordinate's monitor saw.

class axi_agent_exp_item extends uvm_object;
  `uvm_object_utils(axi_agent_exp_item)

  // The direction and ID of the completed transaction
  bit                     m_is_write;
  bit [AxiMaxIdWidth-1:0] m_id;

  // The acceptance record that the subordinate agent published for the transaction, with the
  // request and the response policy, or null if it published none
  axi_sub_txn m_accepted;

  // The expected B response
  bit [AxiRespWidth-1:0]        m_bresp;
  bit [AxiMaxRespUserWidth-1:0] m_buser;

  // The expected R beats. m_rlanes selects the byte lanes of each beat whose value the subordinate
  // must drive as in m_rdata: the active lanes, and the others when it zeroes inactive lanes.
  bit [AxiRespWidth-1:0]     m_rresp[$];
  bit [AxiMaxRUserWidth-1:0] m_ruser[$];
  bit [AxiMaxDataWidth-1:0]  m_rdata[$];
  bit [AxiMaxStrbWidth-1:0]  m_rlanes[$];

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : axi_agent_exp_item


function axi_agent_exp_item::new(string name = "");
  super.new(name);
endfunction : new

function string axi_agent_exp_item::convert2string();
  return $sformatf("expected %0s ID 0x%0h of %0s", m_is_write ? "write" : "read", m_id,
                   (m_accepted != null) ? m_accepted.convert2string() : "no acceptance");
endfunction : convert2string
