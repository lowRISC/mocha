// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Set up by the test before the env is built
class tagctrl_env_cfg extends uvm_object;
  `uvm_object_utils(tagctrl_env_cfg)

  // Build and sample the coverage model, set by +en_cov=1
  bit en_cov;

  // Fail a test that starts the controller and never reads Zeroing from status
  bit check_zeroing_seen;

  // Fail a test that checks fewer set tags than this
  int unsigned min_set_tags_checked;

  // The init_* parameters the testbench builds the controller with
  bit        init_start          = InitStart;
  bit        init_locked         = InitLocked;
  bit [63:0] init_covered_base   = InitCoveredBase;
  bit [63:0] init_covered_top    = InitCoveredTop;
  bit [63:0] init_tag_table_base = InitTagTableBase;

  // The testbench clock and reset generator
  virtual clk_rst_if clk_rst_vif;

  tagctrl_reg_block ral;

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Class specific methods
  // Build and lock the register model at offset 0 of the configuration subordinate
  extern function void initialize();
endclass : tagctrl_env_cfg


function tagctrl_env_cfg::new(string name = "");
  super.new(name);
endfunction : new

function void tagctrl_env_cfg::initialize();
  ral = tagctrl_reg_block::type_id::create("ral");
  ral.build(0);
  ral.lock_model();
endfunction : initialize
