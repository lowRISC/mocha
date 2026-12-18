// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Functional coverage of the system bus accesses and of the DMI accesses, sampled from the
// expectations of the predictor
class riscv_debug_module_env_cov extends uvm_subscriber #(riscv_debug_module_exp_item);
  `uvm_component_utils(riscv_debug_module_env_cov)

  // Each access size of the System Bus Access block, read and written
  covergroup sba_access_cg with function sample(sba_access_size_e size, bit is_read);
    size_cp: coverpoint size {
      bins sizes[] = {SbaAccessSize8b, SbaAccessSize16b, SbaAccessSize32b, SbaAccessSize64b};
    }
    dir_cp: coverpoint is_read;
    size_dir_cross: cross size_cp, dir_cp;
  endgroup : sba_access_cg

  // Each implemented DMI register (debug-system.md "Debug Module Registers"), read and written, on
  // the whole address the agent shifts: an alias of a register is another address
  covergroup dmi_access_cg with function sample(bit [31:0] addr, bit is_read);
    addr_cp: coverpoint addr {
      bins data[]      = {[32'h04:32'h05]};
      bins dmcontrol   = {32'h10};
      bins dmstatus    = {32'h11};
      bins hartinfo    = {32'h12};
      bins haltsum1    = {32'h13};
      bins abstractcs  = {32'h16};
      bins command     = {32'h17};
      bins abstractauto = {32'h18};
      bins progbuf[]   = {[32'h20:32'h27]};
      bins haltsum2    = {32'h34};
      bins haltsum3    = {32'h35};
      bins sbcs        = {32'h38};
      bins sbaddress[] = {[32'h39:32'h3a]};
      bins sbdata[]    = {[32'h3c:32'h3d]};
      bins haltsum0    = {32'h40};
      bins others      = default;
    }
    op_cp: coverpoint is_read;
    addr_op_cross: cross addr_cp, op_cp;
  endgroup : dmi_access_cg

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void write(riscv_debug_module_exp_item t);
endclass : riscv_debug_module_env_cov


function riscv_debug_module_env_cov::new(string name, uvm_component parent);
  super.new(name, parent);
  sba_access_cg = new();
  dmi_access_cg = new();
endfunction : new

function void riscv_debug_module_env_cov::write(riscv_debug_module_exp_item t);
  case (t.m_kind)
    ExpSba: begin
      sba_access_cg.sample(t.m_sba.size, t.m_is_read);
    end
    ExpDmi: begin
      dmi_access_cg.sample(t.m_dmi.addr[31:0], t.m_is_read);
    end
    default: begin
    end
  endcase
endfunction : write
