// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// What the predictor expects of one access completed on the subordinate port of the DUT, and of the
// access that the manager port carries for it
class axi_riscv_atomics_exp_item extends uvm_object;
  `uvm_object_utils(axi_riscv_atomics_exp_item)

  axi_riscv_atomics_access_e m_kind;
  id_t                       m_id;

  // The request of the access
  addr_t                   m_addr;
  bit [AxiLenWidth-1:0]    m_len;
  bit [AxiSizeWidth-1:0]   m_size;
  bit [AxiBurstWidth-1:0]  m_burst;
  bit                      m_lock;
  bit [AxiCacheWidth-1:0]  m_cache;
  bit [AxiProtWidth-1:0]   m_prot;
  bit [AxiRegionWidth-1:0] m_region;

  // The expected B response of a write
  bit [AxiRespWidth-1:0] m_bresp;

  // The expected R beats of a read. m_rlanes selects the byte lanes of each beat that carry data.
  bit [AxiRespWidth-1:0]    m_rresp[$];
  bit [AxiMaxDataWidth-1:0] m_rdata[$];
  bit [AxiMaxStrbWidth-1:0] m_rlanes[$];

  // The access that the manager port carries, to the same location, and the bytes that a write
  // writes to memory
  axi_riscv_atomics_dn_e m_dn;
  bit [7:0]              m_mem_bytes[addr_t];

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : axi_riscv_atomics_exp_item


function axi_riscv_atomics_exp_item::new(string name = "");
  super.new(name);
endfunction : new

function string axi_riscv_atomics_exp_item::convert2string();
  return $sformatf("%0s ID 0x%0h at 0x%0h", m_kind.name(), m_id, m_addr);
endfunction : convert2string
