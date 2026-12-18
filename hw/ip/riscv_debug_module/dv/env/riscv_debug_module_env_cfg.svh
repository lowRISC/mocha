// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class riscv_debug_module_env_cfg extends uvm_object;
  `uvm_object_utils(riscv_debug_module_env_cfg)

  virtual clk_rst_if         clk_rst_vif;
  virtual pins_if #(NumPins) pins_vif;

  // Configuration of the JTAG agent, with jtag_dtm_ral, the model of the DTM registers
  jtag_agent_cfg m_jtag_agent_cfg;

  // Model of the DMI registers, with the frontdoor of the JTAG agent on every register. The
  // predictor is the only component that writes the registers it models into it. The SBA
  // monitor keeps the SBA registers.
  jtag_dmi_reg_block jtag_dmi_ral;

  // Settings and memory of the subordinate agent on the host port
  axi_sub_agent_cfg m_sys_cfg;

  // Parameters of the instance that the testbench hands over: the base address of the debug memory
  // and the image of the debug ROM
  bit [63:0]  m_dm_base_addr;
  rom_image_t m_rom_image;

  // Width of the data buses in bytes and of the host port addresses in bits, which the environment
  // reads from the buses
  int unsigned m_bus_bytes;
  int unsigned m_sba_addr_bits;

  // The number of checks of each kind that the scoreboard must make before the test can pass,
  // which the test sets to prevent a pass without checks
  int unsigned m_min_checks[check_kind_e];

  // Whether the environment drives the DUT, which sets the mode of every agent
  bit is_active = 1'b1;

  // Enable the comparisons of the scoreboard
  bit en_scb = 1'b1;

  // Build the coverage model when +en_cov=1 is set
  bit en_cov;

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Class specific methods

  // Create the agent configurations and the DMI register model, with the reset values of this
  // instance
  extern function void initialize();

  // Record the widths of the buses and set the system bus widths that sbcs reports. Called by the
  // environment in build_phase, before the monitors read them.
  extern function void set_bus_widths(int unsigned addr_bits, int unsigned data_bytes);
endclass : riscv_debug_module_env_cfg


function riscv_debug_module_env_cfg::new(string name = "");
  super.new(name);
endfunction : new

function void riscv_debug_module_env_cfg::initialize();
  riscv_debug_module_sys_mem mem = riscv_debug_module_sys_mem::type_id::create("m_sys_mem");

  m_jtag_agent_cfg           = jtag_agent_cfg::type_id::create("m_jtag_agent_cfg");
  m_jtag_agent_cfg.if_mode   = dv_utils_pkg::Host;
  m_jtag_agent_cfg.is_active = is_active;
  m_jtag_agent_cfg.ir_len    = DmJtagIrLength;
  m_jtag_agent_cfg.en_cov    = 1'b0;
  m_jtag_agent_cfg.jtag_dtm_ral.idcode.set_reset(DmJtagIdcode);

  jtag_dmi_ral = create_jtag_dmi_reg_block(m_jtag_agent_cfg);
  // The generic model has reset values of 0 for what the instance presets (debug spec 0.13.2,
  // 3.12.3, 3.12.4 and 3.12.6)
  jtag_dmi_ral.hartinfo.set_reset(DmHartInfo);
  jtag_dmi_ral.abstractcs.datacount.set_reset(NumDataWords);
  jtag_dmi_ral.abstractcs.progbufsize.set_reset(NumProgBufWords);
  jtag_dmi_ral.dmstatus.authenticated.set_reset(1);

  mem.m_seed             = $urandom_range(255);
  m_sys_cfg              = axi_sub_agent_cfg::type_id::create("m_sys_cfg");
  m_sys_cfg.m_mem        = mem;
  m_sys_cfg.m_aw_ready   = '{$urandom_range(100), 0, $urandom_range(4)};
  m_sys_cfg.m_w_ready    = '{$urandom_range(100), 0, $urandom_range(4)};
  m_sys_cfg.m_ar_ready   = '{$urandom_range(100), 0, $urandom_range(4)};
endfunction : initialize

function void riscv_debug_module_env_cfg::set_bus_widths(int unsigned addr_bits,
                                                         int unsigned data_bytes);
  m_sba_addr_bits = addr_bits;
  m_bus_bytes     = data_bytes;
  // The system bus widths that sbcs presets (debug spec 0.13.2, 3.12.18), which the SBA monitor
  // reads from the model to know which sbaddress and sbdata registers exist.
  // TODO(#980, item 7): which access sizes the module supports is an implementation choice; the
  // vendored module supports every size up to the bus width.
  jtag_dmi_ral.sbcs.sbasize.set_reset(addr_bits);
  jtag_dmi_ral.sbcs.sbaccess8.set_reset(data_bytes >= 1);
  jtag_dmi_ral.sbcs.sbaccess16.set_reset(data_bytes >= 2);
  jtag_dmi_ral.sbcs.sbaccess32.set_reset(data_bytes >= 4);
  jtag_dmi_ral.sbcs.sbaccess64.set_reset(data_bytes >= 8);
  jtag_dmi_ral.sbcs.sbaccess128.set_reset(data_bytes >= 16);
endfunction : set_bus_widths
