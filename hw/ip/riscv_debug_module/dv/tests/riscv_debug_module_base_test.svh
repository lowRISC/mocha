// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Build the environment. This class must be extended: each derived test starts its virtual
// sequence in its own run_phase.
class riscv_debug_module_base_test extends uvm_test;
  `uvm_component_utils(riscv_debug_module_base_test)

  riscv_debug_module_env     env;
  riscv_debug_module_env_cfg cfg;

  // Simulation watchdog, which +test_timeout_ns overrides
  uint64 test_timeout_ns = 10_000_000;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void end_of_elaboration_phase(uvm_phase phase);
  // Stops the run: a test extends this class and replaces run_phase
  extern task run_phase(uvm_phase phase);

  // Class specific methods

  // Give a virtual sequence its handles into the environment, before it is randomized and started
  extern function void init_vseq(riscv_debug_module_base_vseq vseq);
endclass : riscv_debug_module_base_test


function riscv_debug_module_base_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void riscv_debug_module_base_test::build_phase(uvm_phase phase);
  // DVSim uses this report server's summary to determine pass or fail
  dv_report_server report_server = new();

  uvm_report_server::set_server(report_server);

  cfg = riscv_debug_module_env_cfg::type_id::create("cfg");
  if (!uvm_config_db#(virtual clk_rst_if)::get(this, "", "clk_rst_vif", cfg.clk_rst_vif)) begin
    `uvm_fatal(`gfn, "failed to get clk_rst_vif from uvm_config_db")
  end
  if (!uvm_config_db#(virtual pins_if #(NumPins))::get(this, "", "pins_vif", cfg.pins_vif)) begin
    `uvm_fatal(`gfn, "failed to get pins_vif from uvm_config_db")
  end
  if (!uvm_config_db#(bit [63:0])::get(this, "", "dm_base_addr", cfg.m_dm_base_addr)) begin
    `uvm_fatal(`gfn, "failed to get dm_base_addr from uvm_config_db")
  end
  if (!uvm_config_db#(rom_image_t)::get(this, "", "rom_image", cfg.m_rom_image)) begin
    `uvm_fatal(`gfn, "failed to get rom_image from uvm_config_db")
  end
  void'($value$plusargs("en_cov=%0b", cfg.en_cov));
  cfg.initialize();

  env = riscv_debug_module_env::type_id::create("env", this);
  env.cfg = cfg;
endfunction : build_phase

function void riscv_debug_module_base_test::end_of_elaboration_phase(uvm_phase phase);
  void'($value$plusargs("test_timeout_ns=%0d", test_timeout_ns));
  uvm_top.set_timeout(test_timeout_ns * 1ns);
endfunction : end_of_elaboration_phase

task riscv_debug_module_base_test::run_phase(uvm_phase phase);
  `uvm_fatal(`gfn, {"riscv_debug_module_base_test must be extended by a test that starts a ",
                    "virtual sequence"})
endtask : run_phase

function void riscv_debug_module_base_test::init_vseq(riscv_debug_module_base_vseq vseq);
  vseq.cfg        = cfg;
  vseq.m_hart_sqr = env.m_hart_agent.get_sequencer();
  vseq.m_sys_sqr  = env.m_sys_agent.get_sequencer();
endfunction : init_vseq
