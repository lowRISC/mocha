// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The constrained-random self-test: random transfers from the manager agent, one after the other,
// which the subordinate agent answers from the defaults of its configuration. m_seq_cfg holds the
// knobs of the run, which the test hands over before the sequence starts.

class axi_agent_main_vseq extends dv_base_vseq #(
    .CFG_T               (axi_agent_env_cfg),
    .COV_T               (axi_agent_env_cov),
    .VIRTUAL_SEQUENCER_T (axi_agent_virtual_sequencer)
  );
  `uvm_object_utils(axi_agent_main_vseq)

  // Knobs of the run, set by the test
  axi_agent_seq_cfg m_seq_cfg;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : axi_agent_main_vseq


function axi_agent_main_vseq::new(string name = "");
  super.new(name);
endfunction : new

task axi_agent_main_vseq::body();
  axi_agent_random_seq transfers = axi_agent_random_seq::type_id::create("transfers");

  `DV_CHECK_FATAL(m_seq_cfg != null, "The test has not handed over m_seq_cfg")
  transfers.m_seq_cfg = m_seq_cfg;
  transfers.m_addr_lo = cfg.m_addr_lo;
  transfers.m_addr_hi = cfg.m_addr_hi;
  transfers.start(p_sequencer.m_mgr_sequencer, this);
endtask : body
