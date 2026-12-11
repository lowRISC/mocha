// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Functional coverage of the accesses completed on the subordinate port of the DUT
class axi_riscv_atomics_env_cov extends uvm_subscriber #(axi_mon_item);
  `uvm_component_utils(axi_riscv_atomics_env_cov)

  // The kinds of access, and whether each SC succeeds
  covergroup access_cg with function sample(axi_riscv_atomics_access_e kind,
                                            logic [AxiRespWidth-1:0] resp);
    kind_cp: coverpoint kind;
    sc_cp: coverpoint resp iff (kind == AccessSc) {
      bins failed    = {RespOkay};
      bins succeeded = {RespExOkay};
    }
  endgroup : access_cg

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void write(axi_mon_item t);
endclass : axi_riscv_atomics_env_cov


function axi_riscv_atomics_env_cov::new(string name, uvm_component parent);
  super.new(name, parent);
  access_cg = new();
endfunction : new

function void axi_riscv_atomics_env_cov::write(axi_mon_item t);
  axi_mon_write_item witem;
  axi_mon_read_item  ritem;

  if ($cast(witem, t)) begin
    access_cg.sample(witem.m_awlock ? AccessSc : AccessStore, witem.m_bresp);
  end else if ($cast(ritem, t)) begin
    access_cg.sample(ritem.m_arlock ? AccessLr : AccessLoad, RespOkay);
  end
endfunction : write
