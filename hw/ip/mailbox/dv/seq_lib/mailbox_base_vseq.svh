// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class mailbox_base_vseq extends uvm_sequence;
  `uvm_object_utils(mailbox_base_vseq)

  // Started on the null sequencer: the test sets this handle with init_vseq() before randomizing
  mailbox_env_cfg cfg;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task pre_start();
  // Hook for the test vseqs to override with their stimulus. Empty here, so the base vseq only
  // resets the DUT in pre_start.
  extern task body();

  // Class specific methods
  // Reset the DUT and both register models
  extern task dut_init();
endclass : mailbox_base_vseq


function mailbox_base_vseq::new(string name = "");
  super.new(name);
endfunction : new

task mailbox_base_vseq::pre_start();
  super.pre_start();
  if (cfg == null) begin
    `uvm_fatal(`gfn, "cfg is null: the test must call init_vseq() before start()")
  end
  dut_init();
endtask : pre_start

task mailbox_base_vseq::body();
endtask : body

task mailbox_base_vseq::dut_init();
  cfg.clk_rst_vif.apply_reset();
  // Let the drivers see reset deassert before the first access
  wait (cfg.clk_rst_vif.rst_n === 1'b1);
  cfg.clk_rst_vif.wait_clks(1);
  foreach (cfg.ral[i]) begin
    cfg.ral[i].reset();
  end
endtask : dut_init
