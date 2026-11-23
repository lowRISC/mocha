// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Every sequence of the package runs on the virtual sequencer of an active tagctrl_env. None of
// them checks what the DUT returns: that is the scoreboard's job.
class tagctrl_base_seq extends uvm_sequence;
  `uvm_object_utils(tagctrl_base_seq)
  `uvm_declare_p_sequencer(tagctrl_virtual_sequencer)

  // Clock cycles an access may take before the DUT counts as hung. A build that starts from reset
  // holds off the first tagged access while it zeroes the root table of its whole init_* region,
  // about 80000 cycles for the Mocha configuration.
  localparam int unsigned MaxOpClks = InitStart ? 200000 : 10000;

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_base_seq");

  // Class specific methods
  // Run a step on the same sequencer as this sequence
  extern protected task run_step(tagctrl_base_seq step);

  // Send one access and wait for its response. Read data comes back in op.rdata.
  extern protected task run_op(tagctrl_op op);

  // A single 64-bit access to the configuration subordinate
  extern protected task cfg_access(bit write, bit [11:0] offset, bit [63:0] wdata = 0,
                                   output bit [63:0] rdata);
endclass : tagctrl_base_seq


function tagctrl_base_seq::new(string name = "tagctrl_base_seq");
  super.new(name);
endfunction : new

task tagctrl_base_seq::run_step(tagctrl_base_seq step);
  step.start(p_sequencer, this);
endtask : run_step

task tagctrl_base_seq::run_op(tagctrl_op op);
  tagctrl_access_seq step = tagctrl_access_seq::type_id::create("access");
  step.op = op;
  run_step(step);
endtask : run_op

task tagctrl_base_seq::cfg_access(bit write, bit [11:0] offset, bit [63:0] wdata = 0,
                                  output bit [63:0] rdata);
  tagctrl_op op = tagctrl_op::type_id::create("cfg_op");
  if (!op.randomize() with { port == PortCfg;
                             write == local::write;
                             addr == offset;
                             wdata[0] == local::wdata; }) begin
    `uvm_fatal("access", $sformatf("Cannot randomize an access to 0x%03h", offset))
  end
  run_op(op);
  rdata = write ? 0 : op.rdata[0];
endtask : cfg_access
