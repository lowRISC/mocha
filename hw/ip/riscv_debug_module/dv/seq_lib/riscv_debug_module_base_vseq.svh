// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class riscv_debug_module_base_vseq extends uvm_sequence;
  `uvm_object_utils(riscv_debug_module_base_vseq)

  // Started on the null sequencer: the test sets these handles with init_vseq() before randomizing
  riscv_debug_module_env_cfg cfg;
  axi_mgr_sequencer          m_hart_sqr;
  axi_sub_rsp_sequencer_t    m_sys_sqr;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task pre_start();
  // Hook for the test vseqs to override with their stimulus. Empty here, so the base vseq only
  // resets the DUT in pre_start.
  extern task body();

  // Class specific methods

  // Drive the control pins with debug enabled, reset the DUT, then reset the TAP
  extern task dut_init();
endclass : riscv_debug_module_base_vseq


function riscv_debug_module_base_vseq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_base_vseq::pre_start();
  super.pre_start();
  if (cfg == null || m_hart_sqr == null || m_sys_sqr == null) begin
    `uvm_fatal(`gfn, "Handles not set: the test must call init_vseq() before start()")
  end
  dut_init();
endtask : pre_start

task riscv_debug_module_base_vseq::body();
endtask : body

task riscv_debug_module_base_vseq::dut_init();
  // The wrapper captures debug_en_i at the first clock after reset, so the pins are driven before
  cfg.pins_vif.drive_en_pin(PinDebugEnI, 1'b1);
  cfg.pins_vif.drive_en_pin(PinNdmresetAckI, 1'b1);
  cfg.pins_vif.drive_en_pin(PinTestmodeI, 1'b1);
  cfg.pins_vif.drive_en_pin(PinTestRstNI, 1'b1);
  cfg.pins_vif.drive_pin(PinDebugEnI, 1'b1);
  cfg.pins_vif.drive_pin(PinNdmresetAckI, 1'b0);
  cfg.pins_vif.drive_pin(PinTestmodeI, 1'b0);
  cfg.pins_vif.drive_pin(PinTestRstNI, 1'b1);
  cfg.clk_rst_vif.apply_reset();
  // Let the drivers see reset deassert before the first transaction
  wait (cfg.clk_rst_vif.rst_n);
  cfg.clk_rst_vif.wait_clks(2);
  cfg.m_jtag_agent_cfg.vif.do_trst_n();
endtask : dut_init
