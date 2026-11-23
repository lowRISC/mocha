// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Turns the knobs of cfg into one run: reset, an optional register walk, an optional configuration
// and start, an optional wait for Serving, then random accesses one at a time, with the read-backs
// the knobs ask for.
class tagctrl_main_vseq extends tagctrl_base_seq;
  `uvm_object_utils(tagctrl_main_vseq)

  // Set by the test before starting
  tagctrl_seq_cfg cfg;

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_main_vseq");
  extern task body();

  // Class specific methods
  extern protected task walk();
  extern protected task configure_and_start();

  // Read what a tagged write covered, the same way it was written
  extern protected task read_back(tagctrl_op wr);
endclass : tagctrl_main_vseq


function tagctrl_main_vseq::new(string name = "tagctrl_main_vseq");
  super.new(name);
endfunction : new

task tagctrl_main_vseq::body();
  tagctrl_op written[$];
  if (cfg == null) begin
    `uvm_fatal("main", "cfg is null")
  end

  run_step(tagctrl_reset_seq::type_id::create("reset"));
  if (cfg.walk != WalkNone) begin
    walk();
  end
  if (cfg.configure) begin
    configure_and_start();
  end
  if (cfg.await_serving) begin
    run_step(tagctrl_cfg_await_seq::type_id::create("await"));
  end

  for (int unsigned i = 0; i < cfg.num_ops; i++) begin
    tagctrl_knob_op op = tagctrl_knob_op::type_id::create($sformatf("op_%0d", i));
    bit [63:0]      rdata;
    op.cfg = cfg;
    if (!op.randomize()) begin
      `uvm_fatal("main", "Cannot randomize a random access")
    end
    run_op(op);
    if (op.port == PortCfg && op.write && cfg.cfg_write_readback) begin
      cfg_access(1'b0, op.addr, , rdata);
    end
    if (op.port == PortTag && op.write) begin
      written.push_back(op);
    end
  end

  if (cfg.tag_readback) begin
    foreach (written[i]) begin
      read_back(written[i]);
    end
  end
endtask : body

task tagctrl_main_vseq::walk();
  tagctrl_cfg_walk_seq step = tagctrl_cfg_walk_seq::type_id::create("walk");
  step.walk           = cfg.walk;
  step.covered_base   = cfg.covered_base;
  step.covered_top    = cfg.covered_top;
  step.tag_table_base = cfg.tag_table_base;
  run_step(step);
endtask : walk

task tagctrl_main_vseq::configure_and_start();
  tagctrl_cfg_program_seq program_step = tagctrl_cfg_program_seq::type_id::create("program");
  tagctrl_cfg_command_seq start_step   = tagctrl_cfg_command_seq::type_id::create("start");
  program_step.covered_base   = cfg.covered_base;
  program_step.covered_top    = cfg.covered_top;
  program_step.tag_table_base = cfg.tag_table_base;
  run_step(program_step);
  start_step.command = CtrlStart;
  run_step(start_step);
endtask : configure_and_start

task tagctrl_main_vseq::read_back(tagctrl_op wr);
  tagctrl_op rd = tagctrl_op::type_id::create("read_back");
  if (!rd.randomize() with { port == PortTag;
                             !write;
                             id == wr.id;
                             addr == wr.addr;
                             len == wr.len;
                             size == wr.size;
                             burst == wr.burst; }) begin
    `uvm_fatal("main", {"Cannot randomize a read back of ", wr.convert2string()})
  end
  run_op(rd);
endtask : read_back
