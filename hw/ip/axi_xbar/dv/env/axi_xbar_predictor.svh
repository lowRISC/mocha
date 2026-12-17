// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Predict where each request accepted on a host port of the DUT goes, from the PULP crossbar
// documentation: the device port of the rule of the address map that matches its address, the
// rule at the highest position winning when several match, with the index of the host port above
// its ID, or a decode error when no rule matches, since the testbench enables no default port
class axi_xbar_predictor extends uvm_component;
  `uvm_component_utils(axi_xbar_predictor)

  // Set by the environment before build_phase
  axi_xbar_env_cfg cfg;

  // Requests accepted on each host port
  uvm_tlm_analysis_fifo #(axi_mon_item) m_req_fifo[NumHosts];

  // One expectation per request
  uvm_analysis_port #(axi_xbar_exp_item) m_exp_port;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);

  // Class specific methods
  // Return the expectation for request req, accepted on host port host
  extern local function axi_xbar_exp_item predict(int unsigned host, axi_mon_item req);
endclass : axi_xbar_predictor


function axi_xbar_predictor::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_xbar_predictor::build_phase(uvm_phase phase);
  foreach (m_req_fifo[i]) begin
    m_req_fifo[i] = new({"m_req_fifo_", HostName[i]}, this);
  end
  m_exp_port = new("m_exp_port", this);
endfunction : build_phase

task axi_xbar_predictor::run_phase(uvm_phase phase);
  foreach (m_req_fifo[i]) begin
    automatic int unsigned host = i;

    fork
      forever begin
        axi_mon_item req;

        m_req_fifo[host].get(req);
        m_exp_port.write(predict(host, req));
      end
    join_none
  end
endtask : run_phase

function axi_xbar_exp_item axi_xbar_predictor::predict(int unsigned host, axi_mon_item req);
  axi_xbar_exp_item exp = axi_xbar_exp_item::type_id::create("exp");

  exp.m_host       = host;
  exp.m_dir        = req.get_dir();
  exp.m_id         = id_t'(req.get_id());
  exp.m_addr       = addr_t'(req.get_addr());
  exp.m_decode_err = 1'b1;
  for (int i = NumAddrRules - 1; i >= 0; i--) begin
    if (exp.m_addr >= cfg.m_addr_map[i].start_addr && exp.m_addr < cfg.m_addr_map[i].end_addr) begin
      exp.m_decode_err = 1'b0;
      exp.m_device     = cfg.m_addr_map[i].idx;
      break;
    end
  end
  exp.m_dev_id = (id_t'(host) << cfg.m_host_id_width) | exp.m_id;
  return exp;
endfunction : predict
