// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The knobs of tagctrl_static_configuration_test
class tagctrl_static_configuration_seq_cfg extends tagctrl_seq_cfg;
  `uvm_object_utils(tagctrl_static_configuration_seq_cfg)

  constraint static_configuration_c {
    InitStart;
    await_serving == 0;
    walk == WalkNone;
    cfg_weight == 0;
    tag_write_pct inside {[50:90]};
    tag_readback == 1;
    num_ops == MaxOps / 2;
  }

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_static_configuration_seq_cfg");
endclass : tagctrl_static_configuration_seq_cfg


function tagctrl_static_configuration_seq_cfg::new(
  string name = "tagctrl_static_configuration_seq_cfg");
  super.new(name);
endfunction : new
