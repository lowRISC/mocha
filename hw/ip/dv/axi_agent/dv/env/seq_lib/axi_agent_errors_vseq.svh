// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Inject DECERR from a 4KB error page and SLVERR or DECERR from response policies. The scoreboard
// predicts responses from both sources and checks that failed writes leave memory unchanged.

class axi_agent_errors_vseq extends axi_agent_base_vseq;
  `uvm_object_utils(axi_agent_errors_vseq)

  // SLVERR and DECERR responses the test needs, and the most rounds of traffic it adds to get them
  int unsigned m_min_errors       = 5;
  int unsigned m_max_extra_rounds = 10;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : axi_agent_errors_vseq


function axi_agent_errors_vseq::new(string name = "");
  super.new(name);
  m_run_rsp_seq = 1'b1;
  m_latency_max = 4;
  m_error_pct   = 15;
endfunction : new

task axi_agent_errors_vseq::body();
  virtual axi_agent_probe_if probe = cfg.m_probe_vif;

  cfg.m_sub_agent_cfg.m_err_addr_valid = 1'b1;
  cfg.m_sub_agent_cfg.m_err_addr       = AgentErrPage;
  cfg.m_sub_agent_cfg.m_err_addr_mask  = 64'hfff;
  cfg.m_sub_agent_cfg.m_err_resp       = RespDecerr;
  apply_sub_cfgs();
  need("slverr_responses", m_min_errors);
  need("decerr_responses", m_min_errors);
  need("memory_bytes_compared", 100);
  super.body();

  // The response policies pick errors at random, so add traffic until both counts are reached
  for (int unsigned round = 0; round < m_max_extra_rounds; round++) begin
    // Wait one more edge for probe counts to update
    @(posedge cfg.clk_rst_vif.clk);
    if (probe.m_slverr_responses >= m_min_errors && probe.m_decerr_responses >= m_min_errors) begin
      break;
    end
    super.body();
  end
endtask : body
