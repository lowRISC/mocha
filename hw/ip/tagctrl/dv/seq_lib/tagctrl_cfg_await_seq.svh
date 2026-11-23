// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Step: poll status through the register model until Zeroing ends, then read tag_table_top as
// software would to size the tag table
class tagctrl_cfg_await_seq extends tagctrl_base_seq;
  `uvm_object_utils(tagctrl_cfg_await_seq)

  // Each poll takes at least a cycle
  localparam int unsigned MaxPolls = MaxOpClks;

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_cfg_await_seq");
  extern task body();
endclass : tagctrl_cfg_await_seq


function tagctrl_cfg_await_seq::new(string name = "tagctrl_cfg_await_seq");
  super.new(name);
endfunction : new

task tagctrl_cfg_await_seq::body();
  tagctrl_reg_block ral = p_sequencer.cfg.ral;
  uvm_status_e      status;
  uvm_reg_data_t    data;
  for (int unsigned polls = 0; ; polls++) begin
    if (polls > MaxPolls) begin
      `uvm_fatal("await", "Zeroing never ended")
    end
    ral.status.read(status, data, .parent(this));
    if (!data[StatusZeroing]) begin
      break;
    end
  end
  ral.tag_table_top.read(status, data, .parent(this));
endtask : body
