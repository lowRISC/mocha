// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class axi_xbar_base_vseq extends uvm_sequence;
  `uvm_object_utils(axi_xbar_base_vseq)

  // Started on the null sequencer: the test sets these handles with init_vseq() before randomizing
  axi_xbar_env_cfg        cfg;
  axi_mgr_sequencer       m_host_sqr[NumHosts];
  axi_sub_rsp_sequencer_t m_dev_sqr[NumDevices];

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task pre_start();
  // Hook for the test vseqs to override with their stimulus. Empty here, so the base vseq only
  // resets the DUT in pre_start.
  extern task body();

  // Class specific methods
  // Reset the DUT
  extern task dut_init();
endclass : axi_xbar_base_vseq


function axi_xbar_base_vseq::new(string name = "");
  super.new(name);
endfunction : new

task axi_xbar_base_vseq::pre_start();
  super.pre_start();
  if (cfg == null) begin
    `uvm_fatal(`gfn, "Handles not set: the test must call init_vseq() before start()")
  end
  foreach (m_host_sqr[i]) begin
    if (m_host_sqr[i] == null) begin
      `uvm_fatal(`gfn, $sformatf("No sequencer for host port %0s: the test must call init_vseq()",
                                 HostName[i]))
    end
  end
  foreach (m_dev_sqr[i]) begin
    if (m_dev_sqr[i] == null) begin
      `uvm_fatal(`gfn, $sformatf("No sequencer for device port %0s: the test must call init_vseq()",
                                 DeviceName[i]))
    end
  end
  dut_init();
endtask : pre_start

task axi_xbar_base_vseq::body();
endtask : body

task axi_xbar_base_vseq::dut_init();
  cfg.clk_rst_vif.apply_reset();
  // Let the drivers see reset deassert before the first transaction
  wait (cfg.clk_rst_vif.rst_n);
  cfg.clk_rst_vif.wait_clks(1);
endtask : dut_init
