// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Step: walk the register map in offset order. WalkRead reads every 8-byte offset of the 4 KiB.
// WalkWriteRead reads, writes and reads again each register of the register model: control writes
// carry no command, and the region registers are written with the values below.
class tagctrl_cfg_walk_seq extends tagctrl_base_seq;
  `uvm_object_utils(tagctrl_cfg_walk_seq)

  // Set before starting
  tagctrl_walk_e walk;
  bit [63:0]     covered_base;
  bit [63:0]     covered_top;
  bit [63:0]     tag_table_base;

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_cfg_walk_seq");
  extern task body();

  // Class specific methods
  extern local function bit [63:0] write_value(bit [11:0] offset);
endclass : tagctrl_cfg_walk_seq


function tagctrl_cfg_walk_seq::new(string name = "tagctrl_cfg_walk_seq");
  super.new(name);
endfunction : new

task tagctrl_cfg_walk_seq::body();
  uvm_reg    regs[$];
  bit [63:0] rdata;

  if (walk == WalkRead) begin
    for (int unsigned offset = 0; offset < CfgSpaceBytes; offset += 8) begin
      cfg_access(1'b0, offset, , rdata);
    end
    return;
  end
  p_sequencer.cfg.ral.get_registers(regs);
  regs.sort() with (item.get_offset());
  foreach (regs[i]) begin
    bit [11:0] offset = regs[i].get_offset();
    cfg_access(1'b0, offset, , rdata);
    cfg_access(1'b1, offset, write_value(offset), rdata);
    cfg_access(1'b0, offset, , rdata);
  end
endtask : body

function bit [63:0] tagctrl_cfg_walk_seq::write_value(bit [11:0] offset);
  bit [63:0] value = {$urandom, $urandom};
  case (offset)
    RegControl:      return value & ~CtrlCmdMask;
    RegCoveredBase:  return covered_base;
    RegCoveredTop:   return covered_top;
    RegTagTableBase: return tag_table_base;
    default:         return value;
  endcase
endfunction : write_value
