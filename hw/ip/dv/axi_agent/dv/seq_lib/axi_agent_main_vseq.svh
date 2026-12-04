// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The constrained-random self-test: workers send random transfers from the manager agent at the
// same time, alongside the 17- and 256-beat bursts, and the subordinate agent answers from the
// defaults of its configuration. The bursts give every run writes and reads to check. m_seq_cfg
// holds the knobs of the run, which the test hands over before the sequence starts.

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
  axi_agent_busy_bytes busy = axi_agent_busy_bytes::type_id::create("busy");

  `DV_CHECK_FATAL(m_seq_cfg != null, "The test has not handed over m_seq_cfg")
  fork
    begin : long_bursts
      axi_agent_long_bursts_seq bursts = axi_agent_long_bursts_seq::type_id::create("bursts");

      bursts.m_busy    = busy;
      bursts.m_addr_lo = cfg.m_addr_lo;
      bursts.m_addr_hi = cfg.m_addr_hi;
      bursts.start(p_sequencer.m_mgr_sequencer, this);
    end : long_bursts
    begin : workers
      for (int unsigned w = 0; w < m_seq_cfg.num_workers; w++) begin
        axi_agent_random_seq worker =
            axi_agent_random_seq::type_id::create($sformatf("worker_%0d", w));

        worker.m_seq_cfg = m_seq_cfg;
        worker.m_busy    = busy;
        worker.m_addr_lo = cfg.m_addr_lo;
        worker.m_addr_hi = cfg.m_addr_hi;
        fork
          begin : worker_thread
            worker.start(p_sequencer.m_mgr_sequencer, this);
          end : worker_thread
        join_none
      end
      wait fork;
    end : workers
  join
endtask : body
