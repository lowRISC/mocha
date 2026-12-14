// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Constrained-random bursts on the AXI port of the DUT, one at a time, each waiting for the
// response of the previous one, with instr_type_i set for the whole run. m_seq_cfg holds the knobs
// of the run, which the test hands over before the sequence starts.
class axi_to_tlul_main_vseq extends axi_to_tlul_base_vseq;
  `uvm_object_utils(axi_to_tlul_main_vseq)

  // Knobs of the run, set by the test
  axi_to_tlul_seq_cfg m_seq_cfg;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : axi_to_tlul_main_vseq


function axi_to_tlul_main_vseq::new(string name = "");
  super.new(name);
endfunction : new

task axi_to_tlul_main_vseq::body();
  `DV_CHECK_FATAL(m_seq_cfg != null, "The test has not handed over m_seq_cfg")
  cfg.instr_type_vif.drive(m_seq_cfg.instr_type);
  repeat (m_seq_cfg.num_bursts) begin
    axi_to_tlul_burst_seq burst = axi_to_tlul_burst_seq::type_id::create("burst");

    burst.m_seq_cfg = m_seq_cfg;
    burst.m_mgr_sqr = m_mgr_sqr;
    burst.start(null, this);
  end
endtask : body
