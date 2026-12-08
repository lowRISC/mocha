// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Environment configuration for the AXI agent self-test: the bus between the two agents, the window
// that the traffic uses and the subordinate settings

class axi_agent_env_cfg extends dv_base_env_cfg;
  `uvm_object_utils(axi_agent_env_cfg)

  // Subordinate configuration, shared with the predictor and the scoreboard
  axi_sub_agent_cfg m_sub_agent_cfg;

  // Bus widths in bits, the same on both interfaces
  int unsigned m_data_width = 64;
  int unsigned m_id_width   = 5;
  int unsigned m_addr_width = 32;
  int unsigned m_user_width = 2;

  // Widths of BUSER and RUSER, from m_user_width. axi_if::set_user_width gives every USER signal
  // that width, and RUSER carries a data half and a response half.
  int unsigned m_buser_width;
  int unsigned m_ruser_width;

  // The address window that the traffic uses: AxiWinBytes anywhere in the address space, so that
  // the upper address bits carry traffic too
  rand bit [AxiMaxAddrWidth-1:0] m_addr_lo;
  bit [AxiMaxAddrWidth-1:0]      m_addr_hi;

  // Randomize idle payload policy per run unless +axi_drive_x_when_idle fixes it (see
  // axi_if::drive_x_when_idle)
  rand bit m_drive_x_when_idle;

  // Randomize legal subordinate settings. A nonzero default byte exposes managers that read X as
  // zero.
  rand bit       m_zero_inactive_lanes;
  rand bit [7:0] m_default_byte;

  constraint addr_window_c {
    (m_addr_lo % AxiWinBytes) == 0;
    (m_addr_lo >> m_addr_width) == 0;
  }

  // Favor idle X to expose sampling outside handshakes
  constraint drive_x_when_idle_c {
    m_drive_x_when_idle dist {1'b1 := 3, 1'b0 := 1};
  }

  // Favor zeroed inactive lanes but also exercise nonzero lanes
  constraint zero_inactive_lanes_c {
    m_zero_inactive_lanes dist {1'b1 := 3, 1'b0 := 1};
  }

  constraint default_byte_c {
    m_default_byte != 8'h00;
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function void post_randomize();

  // Class specific methods
  extern virtual function void initialize();
endclass : axi_agent_env_cfg


function axi_agent_env_cfg::new(string name = "");
  super.new(name);
endfunction : new

function void axi_agent_env_cfg::post_randomize();
  super.post_randomize();
  void'($value$plusargs("axi_drive_x_when_idle=%0b", m_drive_x_when_idle));
  m_sub_agent_cfg.m_zero_inactive_lanes = m_zero_inactive_lanes;
  m_sub_agent_cfg.m_default_byte        = m_default_byte;

  m_buser_width = m_user_width;
  m_ruser_width = 2 * m_user_width;
  m_addr_hi     = m_addr_lo + AxiWinBytes - 1;
endfunction : post_randomize

function void axi_agent_env_cfg::initialize();
  // No register model, so set the flag checked by dv_base_env_cfg::pre_randomize
  is_initialized = 1'b1;
  ral_model_names.delete();

  m_sub_agent_cfg       = axi_sub_agent_cfg::type_id::create("m_sub_agent_cfg");
  m_sub_agent_cfg.m_mem = axi_mem_model_t::type_id::create("m_mem");
endfunction : initialize
