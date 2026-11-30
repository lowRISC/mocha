// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Sampled by tagctrl_scoreboard from accesses that matched their expectation
class tagctrl_env_cov extends uvm_object;
  `uvm_object_utils(tagctrl_env_cov)

  // A configuration access by register and direction
  covergroup cfg_access_cg with function sample(bit [11:0] offset, bit write);
    cp_offset: coverpoint offset {
      bins status         = {RegStatus};
      bins control        = {RegControl};
      bins covered_base   = {RegCoveredBase};
      bins covered_top    = {RegCoveredTop};
      bins tag_table_base = {RegTagTableBase};
      bins tag_table_top  = {RegTagTableTop};
      bins other          = {[12'h030:12'hff8]};
    }
    cp_write: coverpoint write;
    cp_offset_x_write: cross cp_offset, cp_write;
  endgroup

  // Whether the last status read showed Locked, which only a reset clears
  // (tag_controller.adoc:462-465)
  local bit locked;

  // A control write by its command bits {lock, stop, resume, start}, locked or not. A write that
  // is not one-hot is ignored (tag_controller.adoc:430-431).
  covergroup control_cg with function sample(bit [3:0] cmd, bit locked);
    cp_cmd: coverpoint cmd {
      bins start    = {4'b0001};
      bins resume   = {4'b0010};
      bins stop     = {4'b0100};
      bins lock     = {4'b1000};
      bins none     = {4'b0000};
      bins multiple = {[0:15]} with ($countones(item) > 1);
    }
    cp_locked: coverpoint locked;
    cp_cmd_x_locked: cross cp_cmd, cp_locked;
  endgroup

  // The state a status read showed
  covergroup status_state_cg with function sample(bit [3:0] state, bit locked);
    cp_state: coverpoint state {
      bins serving      = {4'b0001};
      bins zeroing      = {4'b0010};
      bins flushing     = {4'b0100};
      bins unconfigured = {4'b1000};
    }
    cp_locked: coverpoint locked;
  endgroup

  // The tag of a covered chunk read back whole after it was written, by the number of chunks
  // the read touched
  covergroup tag_roundtrip_cg with function sample(bit tag, int unsigned chunks);
    cp_tag: coverpoint tag;
    cp_chunks: coverpoint chunks {
      bins single   = {1};
      bins multiple = {[2:$]};
    }
    cp_tag_x_chunks: cross cp_tag, cp_chunks;
  endgroup

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_env_cov");

  // Class specific methods
  extern function void reset();
  extern function void sample_status(bit [63:0] data);

  // data is the written value with the bytes its strobes leave out cleared
  extern function void sample_control(bit [63:0] data);
endclass : tagctrl_env_cov


function tagctrl_env_cov::new(string name = "tagctrl_env_cov");
  super.new(name);
  cfg_access_cg    = new();
  control_cg       = new();
  status_state_cg  = new();
  tag_roundtrip_cg = new();
endfunction : new

function void tagctrl_env_cov::reset();
  locked = 1'b0;
endfunction : reset

function void tagctrl_env_cov::sample_status(bit [63:0] data);
  locked = data[StatusLocked];
  status_state_cg.sample(data[3:0], locked);
endfunction : sample_status

function void tagctrl_env_cov::sample_control(bit [63:0] data);
  control_cg.sample({data[24], data[16], data[8], data[0]}, locked);
endfunction : sample_control
