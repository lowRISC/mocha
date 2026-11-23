// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The knobs of tagctrl_control_start_test
class tagctrl_control_start_seq_cfg extends tagctrl_seq_cfg;
  `uvm_object_utils(tagctrl_control_start_seq_cfg)

  constraint control_start_c {
    configure == 1;
    baseline_cfg == 1;
    walk == WalkNone;
    tag_weight == 0;
    cfg_scope == CfgScopeStatus;
    cfg_write_pct == 0;
    num_ops inside {[1:4]};
  }

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_control_start_seq_cfg");
endclass : tagctrl_control_start_seq_cfg


function tagctrl_control_start_seq_cfg::new(string name = "tagctrl_control_start_seq_cfg");
  super.new(name);
endfunction : new
