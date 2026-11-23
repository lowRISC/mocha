// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The knobs of tagctrl_region_registers_readback_test
class tagctrl_region_registers_readback_seq_cfg extends tagctrl_seq_cfg;
  `uvm_object_utils(tagctrl_region_registers_readback_seq_cfg)

  constraint region_registers_readback_c {
    configure == 0;
    walk == WalkNone;
    tag_weight == 0;
    cfg_scope == CfgScopeRegion;
    cfg_write_pct == 100;
    region_any == 1;
    cfg_write_readback == 1;
    num_ops >= 6;
  }

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_region_registers_readback_seq_cfg");
endclass : tagctrl_region_registers_readback_seq_cfg


function tagctrl_region_registers_readback_seq_cfg::new(
  string name = "tagctrl_region_registers_readback_seq_cfg");
  super.new(name);
endfunction : new
