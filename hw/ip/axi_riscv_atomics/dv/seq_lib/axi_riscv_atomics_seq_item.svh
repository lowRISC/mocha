// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// One access of a RISC-V hart on the subordinate port of the DUT. axi_riscv_atomics_main_vseq picks
// it from the knobs of the run, so only the constraints that make an access legal are here.
class axi_riscv_atomics_seq_item extends uvm_sequence_item;
  `uvm_object_utils(axi_riscv_atomics_seq_item)

  rand axi_riscv_atomics_access_e m_kind;

  // AXI ID of the hart
  rand id_t m_id;

  // Address, size and number of beats minus one of an INCR burst
  rand addr_t                 m_addr;
  rand bit [AxiSizeWidth-1:0] m_size;
  rand bit [AxiLenWidth-1:0]  m_len;

  // LR and SC access one word or doubleword (RISC-V A extension) in a single transfer
  constraint lrsc_c {
    (m_kind inside {AccessLr, AccessSc}) -> (m_len == 0 && m_size inside {2, 3});
  }

  constraint aligned_c {
    (m_addr & ((addr_t'(1) << m_size) - 1)) == 0;
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : axi_riscv_atomics_seq_item


function axi_riscv_atomics_seq_item::new(string name = "");
  super.new(name);
endfunction : new

function string axi_riscv_atomics_seq_item::convert2string();
  return $sformatf("%0s ID 0x%0h at 0x%0h, %0d beats of %0d bytes", m_kind.name(), m_id, m_addr,
                   m_len + 1, 1 << m_size);
endfunction : convert2string
