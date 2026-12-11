// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Build the environment. This class must be extended: each derived test starts its virtual
// sequence in its own run_phase.
class axi_to_tlul_base_test extends uvm_test;
  `uvm_component_utils(axi_to_tlul_base_test)

  axi_to_tlul_env     env;
  axi_to_tlul_env_cfg cfg;

  // Simulation watchdog, not a design limit; override with +test_timeout_ns
  uint64 test_timeout_ns = 10_000_000;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void end_of_elaboration_phase(uvm_phase phase);
  // Stops the run: a test extends this class and replaces run_phase
  extern task run_phase(uvm_phase phase);

  // Class specific methods
  // Give a virtual sequence its handles into the environment, before it is randomized and started
  extern function void init_vseq(axi_to_tlul_base_vseq vseq);
endclass : axi_to_tlul_base_test


function axi_to_tlul_base_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_to_tlul_base_test::build_phase(uvm_phase phase);
  // DVSim uses this report server's summary to determine pass or fail
  dv_report_server report_server = new();

  uvm_report_server::set_server(report_server);

  cfg = axi_to_tlul_env_cfg::type_id::create("cfg");
  if (!uvm_config_db#(virtual clk_rst_if)::get(this, "", "clk_rst_vif", cfg.clk_rst_vif)) begin
    `uvm_fatal(`gfn, "failed to get clk_rst_vif from uvm_config_db")
  end
  if (!uvm_config_db#(instr_type_vif_t)::get(this, "", "instr_type_vif", cfg.instr_type_vif)) begin
    `uvm_fatal(`gfn, "failed to get instr_type_vif from uvm_config_db")
  end
  void'($value$plusargs("en_cov=%0b", cfg.en_cov));
  cfg.initialize();

  env = axi_to_tlul_env::type_id::create("env", this);
  env.cfg = cfg;
endfunction : build_phase

function void axi_to_tlul_base_test::end_of_elaboration_phase(uvm_phase phase);
  void'($value$plusargs("test_timeout_ns=%0d", test_timeout_ns));
  uvm_top.set_timeout(test_timeout_ns * 1ns);
endfunction : end_of_elaboration_phase

task axi_to_tlul_base_test::run_phase(uvm_phase phase);
  `uvm_fatal(`gfn,
             "axi_to_tlul_base_test must be extended by a test that starts a virtual sequence")
endtask : run_phase

function void axi_to_tlul_base_test::init_vseq(axi_to_tlul_base_vseq vseq);
  vseq.cfg       = cfg;
  vseq.m_mgr_sqr = env.m_mgr_agent.get_sequencer();
  vseq.m_tl_sqr  = env.m_tl_agent.sequencer;
endfunction : init_vseq
