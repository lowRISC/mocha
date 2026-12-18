// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The memory of the subordinate agent on the host port, the system bus. A byte that no write
// reached reads as a hash of its address, so that a read beat that the DUT moves to another lane
// or takes from another address shows in the read data.
class riscv_debug_module_sys_mem extends axi_mem_model_t;
  `uvm_object_utils(riscv_debug_module_sys_mem)

  // Mixed into the value of every byte that no write reached
  bit [7:0] m_seed;

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Methods extending base methods from mem_model
  extern virtual function bit [7:0] read_byte(mem_addr_t addr);
  extern virtual function bit addr_is_mapped(mem_addr_t addr);
endclass : riscv_debug_module_sys_mem


function riscv_debug_module_sys_mem::new(string name = "");
  super.new(name);
endfunction : new

function bit [7:0] riscv_debug_module_sys_mem::read_byte(mem_addr_t addr);
  bit [63:0] hash;

  if (addr_exists(addr)) begin
    return super.read_byte(addr);
  end
  // Multiplicative hashing: the top byte of the product depends on every bit of the address
  hash = 64'(addr) * 64'h9e37_79b9_7f4a_7c15;
  return m_seed ^ hash[63:56];
endfunction : read_byte

function bit riscv_debug_module_sys_mem::addr_is_mapped(mem_addr_t addr);
  return 1'b1;
endfunction : addr_is_mapped
