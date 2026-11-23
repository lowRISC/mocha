// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The knobs of tagctrl_register_map_test
class tagctrl_register_map_seq_cfg extends tagctrl_seq_cfg;
  `uvm_object_utils(tagctrl_register_map_seq_cfg)

  constraint register_map_c {
    configure == 0;
    baseline_cfg == 1;
    walk == WalkWriteRead;
    tag_weight == 0;
    cfg_scope == CfgScopeStatus;
    cfg_write_pct == 0;
    num_ops == 1;
  }

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_register_map_seq_cfg");
endclass : tagctrl_register_map_seq_cfg


function tagctrl_register_map_seq_cfg::new(string name = "tagctrl_register_map_seq_cfg");
  super.new(name);
endfunction : new
