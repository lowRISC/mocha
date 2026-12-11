// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// What the predictor expects of one burst completed on the AXI port of the DUT: the TL-UL accesses
// that carry its bytes, in order, and the instr_type that they carry
class axi_to_tlul_exp_item extends uvm_object;
  `uvm_object_utils(axi_to_tlul_exp_item)

  // The completed burst, whose responses the scoreboard checks against the TL-UL accesses
  axi_mon_item m_burst;

  // The request of the burst
  bit                    m_write;
  bit                    m_lock;
  burst_e                m_burst_type;
  bit [AxiLenWidth-1:0]  m_len;
  bit [AxiSizeWidth-1:0] m_size;

  // The converter does not support the burst, so it answers SLVERR with no TL-UL access
  bit m_unsupported;

  axi_to_tlul_access_t   m_accesses[$];
  prim_mubi_pkg::mubi4_t m_instr_type;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : axi_to_tlul_exp_item


function axi_to_tlul_exp_item::new(string name = "");
  super.new(name);
endfunction : new

function string axi_to_tlul_exp_item::convert2string();
  return $sformatf("%0s ID 0x%0h at 0x%0h (%0s%0s, %0d beats of %0d bytes)",
                   m_write ? "Write" : "Read", m_burst.get_id(), m_burst.get_addr(),
                   m_lock ? "exclusive " : "", m_burst_type.name(), m_len + 1, 1 << m_size);
endfunction : convert2string
