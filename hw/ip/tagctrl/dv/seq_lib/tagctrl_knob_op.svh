// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// A random access shaped by the knobs of a tagctrl_seq_cfg
class tagctrl_knob_op extends tagctrl_op;
  `uvm_object_utils(tagctrl_knob_op)

  // Set before randomising
  tagctrl_seq_cfg cfg;

  constraint port_c {
    port dist {PortCfg := cfg.cfg_weight, PortTag := cfg.tag_weight};
    cfg.cfg_weight == 0 -> port == PortTag;
    cfg.tag_weight == 0 -> port == PortCfg;
  }

  constraint write_c {
    port == PortCfg -> write dist {1 := cfg.cfg_write_pct, 0 := 100 - cfg.cfg_write_pct};
    port == PortTag -> write dist {1 := cfg.tag_write_pct, 0 := 100 - cfg.tag_write_pct};
    port == PortCfg && cfg.cfg_write_pct == 0 -> !write;
    port == PortCfg && cfg.cfg_write_pct == 100 -> write;
    port == PortTag && cfg.tag_write_pct == 0 -> !write;
    port == PortTag && cfg.tag_write_pct == 100 -> write;
  }

  // Accesses on the configuration subordinate mostly go to the registers. Control writes carry
  // no command: the configuration steps issue the start.
  constraint cfg_addr_c {
    port == PortCfg -> {
      cfg.cfg_scope == CfgScopeAll -> addr dist {[0:RegTagTableTop] :/ 8,
                                                 [RegTagTableTop + 8:CfgSpaceBytes - 8] :/ 2};
      cfg.cfg_scope == CfgScopeRegion -> addr inside {RegCoveredBase, RegCoveredTop,
                                                      RegTagTableBase};
      cfg.cfg_scope == CfgScopeStatus -> addr == RegStatus;
      write && addr == RegControl -> (wdata[0] & CtrlCmdMask) == 0;
    }
  }

  // Unless region_any is set, a region register write puts back the value of the knobs
  constraint region_write_c {
    port == PortCfg && write && !cfg.region_any -> {
      addr == RegCoveredBase -> wdata[0] == cfg.covered_base;
      addr == RegCoveredTop -> wdata[0] == cfg.covered_top;
      addr == RegTagTableBase -> wdata[0] == cfg.tag_table_base;
    }
  }

  // Bursts of whole aligned chunks in the covered region, each chunk carrying one tag. V1 keeps
  // each burst within one 64-byte line.
  constraint tag_c {
    port == PortTag -> {
      addr - cfg.covered_base < cfg.covered_top - cfg.covered_base;
      size == $clog2(BusBytes);
      addr % ChunkBytes == 0;
      (len + 1) % (ChunkBytes / BusBytes) == 0;
      addr % 64 + (len + 1) * BusBytes <= 64;
      foreach (wuser[j]) {
        j % (ChunkBytes / BusBytes) != 0 -> wuser[j] == wuser[j - 1];
      }
    }
  }

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_knob_op");
endclass : tagctrl_knob_op


function tagctrl_knob_op::new(string name = "tagctrl_knob_op");
  super.new(name);
endfunction : new
