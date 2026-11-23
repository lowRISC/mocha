// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The knobs of tagctrl_reset_state_test
class tagctrl_reset_state_seq_cfg extends tagctrl_seq_cfg;
  `uvm_object_utils(tagctrl_reset_state_seq_cfg)

  constraint reset_state_c {
    configure == 0;
    walk == WalkRead;
    tag_weight == 0;
    cfg_scope == CfgScopeAll;
    cfg_write_pct == 0;
    num_ops >= 20;
  }

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_reset_state_seq_cfg");
endclass : tagctrl_reset_state_seq_cfg


function tagctrl_reset_state_seq_cfg::new(string name = "tagctrl_reset_state_seq_cfg");
  super.new(name);
endfunction : new
