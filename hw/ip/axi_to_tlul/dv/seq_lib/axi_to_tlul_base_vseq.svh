// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class axi_to_tlul_base_vseq extends uvm_sequence;
  `uvm_object_utils(axi_to_tlul_base_vseq)

  // Started on the null sequencer: the test sets these handles with init_vseq() before randomizing
  axi_to_tlul_env_cfg cfg;
  axi_mgr_sequencer   m_mgr_sqr;
  tl_sequencer        m_tl_sqr;

  // The device that answers the TL-UL port of the DUT from pre_start() to post_start()
  protected axi_to_tlul_device_seq m_device_seq;

  // Standard SV/UVM methods
  extern function new(string name = "");
  // Reset the DUT and start the TL-UL device
  extern task pre_start();
  // Hook for the test vseqs to override with their stimulus. Empty here, so the base vseq only
  // resets the DUT.
  extern task body();
  // Stop the TL-UL device once it has answered every request
  extern task post_start();

  // Class specific methods
  // Reset the DUT
  extern task dut_init();
endclass : axi_to_tlul_base_vseq


function axi_to_tlul_base_vseq::new(string name = "");
  super.new(name);
endfunction : new

task axi_to_tlul_base_vseq::pre_start();
  super.pre_start();
  if (cfg == null || m_mgr_sqr == null || m_tl_sqr == null) begin
    `uvm_fatal(`gfn, "Handles not set: the test must call init_vseq() before start()")
  end
  dut_init();
  m_device_seq = axi_to_tlul_device_seq::type_id::create("m_device_seq");
  fork
    m_device_seq.start(m_tl_sqr);
  join_none
endtask : pre_start

task axi_to_tlul_base_vseq::body();
endtask : body

task axi_to_tlul_base_vseq::post_start();
  m_device_seq.seq_stop();
  super.post_start();
endtask : post_start

task axi_to_tlul_base_vseq::dut_init();
  cfg.clk_rst_vif.apply_reset();
  // Let the drivers see reset deassert before the first burst
  wait (cfg.clk_rst_vif.rst_n);
  cfg.clk_rst_vif.wait_clks(1);
endtask : dut_init
