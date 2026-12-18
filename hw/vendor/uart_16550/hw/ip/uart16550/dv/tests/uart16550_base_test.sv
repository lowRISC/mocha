// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

virtual class uart16550_base_test extends uvm_test;
  `uvm_component_new
  uart16550_env_cfg cfg;
  uart16550_env env;
  bit completed;

  pure virtual function uart16550_base_vseq make_vseq();

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    cfg = uart16550_env_cfg::type_id::create("cfg");
    cfg.initialize();
    void'($value$plusargs("en_cov=%b", cfg.en_cov));
    uvm_config_db#(uart16550_env_cfg)::set(this, "env", "cfg", cfg);
    env = uart16550_env::type_id::create("env", this);
  endfunction

  task run_phase(uvm_phase phase);
    uart16550_base_vseq seq = make_vseq();
    phase.raise_objection(this);
    fork begin : watchdog
      fork
        seq.start(env.vseqr);
        begin
          #1ms;
          `uvm_fatal(`gfn, "Whole-test limit of 1 ms reached")
        end
      join_any
      disable fork;
    end join
    // Allow monitors to publish the last response before ending the run phase.
    cfg.clk_rst_vif.wait_clks(1);
    completed = 1;
    phase.drop_objection(this);
  endtask

  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if (!completed) `uvm_error(`gfn, "Test did not complete")
  endfunction
endclass
