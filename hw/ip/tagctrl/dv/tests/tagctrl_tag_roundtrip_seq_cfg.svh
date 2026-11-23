// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The knobs of tagctrl_tag_roundtrip_test
class tagctrl_tag_roundtrip_seq_cfg extends tagctrl_seq_cfg;
  `uvm_object_utils(tagctrl_tag_roundtrip_seq_cfg)

  constraint tag_roundtrip_c {
    configure == !InitStart;
    baseline_cfg == !InitStart;
    await_serving == 1;
    walk == WalkNone;
    cfg_weight == 0;
    tag_write_pct inside {[50:90]};
    tag_readback == 1;
    num_ops == MaxOps / 2;
  }

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_tag_roundtrip_seq_cfg");
endclass : tagctrl_tag_roundtrip_seq_cfg


function tagctrl_tag_roundtrip_seq_cfg::new(string name = "tagctrl_tag_roundtrip_seq_cfg");
  super.new(name);
endfunction : new
