// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`uvm_analysis_imp_decl(_sub_accept)
`uvm_analysis_imp_decl(_sub_txn)

// Reference model of the subordinate agent. Take the acceptance records that the agent publishes
// and the transactions that the subordinate's monitor sees complete, keep a byte memory of what the
// bus wrote, and publish what each completed transaction should have returned: OKAY with the USER
// values of the accepted policy, and read data from the memory, or the configured default byte
// where nothing was written. The model takes the request and the write data from the bus, never
// the response.

class axi_agent_predictor extends uvm_component;
  `uvm_component_utils(axi_agent_predictor)

  typedef bit [AxiMaxIdWidth-1:0]   id_t;
  typedef bit [AxiMaxAddrWidth-1:0] addr_t;

  // The environment configuration, which the scoreboard hands over
  axi_agent_env_cfg cfg;

  // Acceptance records from the subordinate agent and transactions completed at the subordinate
  uvm_analysis_imp_sub_accept #(axi_sub_txn, axi_agent_predictor)  m_sub_accept_imp;
  uvm_analysis_imp_sub_txn    #(axi_mon_item, axi_agent_predictor) m_sub_txn_imp;

  // One expectation per completed transaction
  uvm_analysis_port #(axi_agent_exp_item) m_exp_port;

  // Acceptances whose transaction has not completed, per direction (1 for writes) and ID, oldest
  // first
  local axi_sub_txn m_accepts[2][id_t][$];

  // Reference memory, one entry per written byte
  local bit [7:0] m_mem[addr_t];

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);

  // Class specific methods

  // Keep an acceptance record until its transaction completes
  extern function void write_sub_accept(axi_sub_txn rec);

  // Publish the expectation for a transaction completed at the subordinate, and write its strobed
  // bytes to the reference memory
  extern function void write_sub_txn(axi_mon_item item);

  // Return the bytes that the bus wrote, for the comparison with the subordinate's memory
  extern function void get_memory(output bit [7:0] mem[addr_t]);

  // Return the acceptances whose transaction never completed
  extern function void get_open_accepts(output axi_sub_txn recs[$]);

  // Return the byte that a read of addr should return
  extern local function bit [7:0] expected_byte(addr_t addr);

  extern local function void predict_write(axi_mon_write_item item, axi_agent_exp_item exp);
  extern local function void predict_read(axi_mon_read_item item, axi_agent_exp_item exp);
endclass : axi_agent_predictor


function axi_agent_predictor::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_agent_predictor::build_phase(uvm_phase phase);
  m_sub_accept_imp = new("m_sub_accept_imp", this);
  m_sub_txn_imp    = new("m_sub_txn_imp", this);
  m_exp_port       = new("m_exp_port", this);
endfunction : build_phase

function void axi_agent_predictor::write_sub_accept(axi_sub_txn rec);
  m_accepts[rec.m_is_write][id_t'(rec.m_req.m_id)].push_back(rec);
endfunction : write_sub_accept

function void axi_agent_predictor::write_sub_txn(axi_mon_item item);
  axi_agent_exp_item exp = axi_agent_exp_item::type_id::create("exp");
  axi_mon_write_item witem;
  axi_mon_read_item  ritem;

  exp.m_is_write = item.get_dir() == AXI_WRITE;
  exp.m_id       = id_t'(item.get_id());
  if (m_accepts[exp.m_is_write].exists(exp.m_id) &&
      m_accepts[exp.m_is_write][exp.m_id].size() > 0) begin
    exp.m_accepted = m_accepts[exp.m_is_write][exp.m_id].pop_front();
  end

  if ($cast(witem, item)) begin
    predict_write(witem, exp);
  end else if ($cast(ritem, item)) begin
    predict_read(ritem, exp);
  end
  m_exp_port.write(exp);
endfunction : write_sub_txn

function void axi_agent_predictor::get_memory(output bit [7:0] mem[addr_t]);
  mem = m_mem;
endfunction : get_memory

function void axi_agent_predictor::get_open_accepts(output axi_sub_txn recs[$]);
  recs.delete();
  foreach (m_accepts[dir, id]) begin
    recs = {recs, m_accepts[dir][id]};
  end
endfunction : get_open_accepts

function bit [7:0] axi_agent_predictor::expected_byte(addr_t addr);
  if (m_mem.exists(addr)) begin
    return m_mem[addr];
  end
  return cfg.m_sub_agent_cfg.m_default_byte;
endfunction : expected_byte

function void axi_agent_predictor::predict_write(axi_mon_write_item item, axi_agent_exp_item exp);
  int unsigned bus_bytes = cfg.m_data_width / 8;

  exp.m_bresp = AxiRespOkay;
  if (exp.m_accepted != null) begin
    exp.m_buser = exp.m_accepted.m_policy.m_buser;
  end

  for (int unsigned n = 0; n < item.m_wdata.size(); n++) begin
    addr_t       beat_addr;
    int unsigned lower, upper;

    beat_lanes(item.m_awaddr, item.m_awsize, item.m_awlen, item.m_awburst, bus_bytes, n, beat_addr,
               lower, upper);
    for (int unsigned lane = lower; lane <= upper; lane++) begin
      if (item.m_wstrb[n][lane] === 1'b1) begin
        m_mem[beat_addr - (beat_addr % bus_bytes) + lane] = item.m_wdata[n][8 * lane +: 8];
      end
    end
  end
endfunction : predict_write

function void axi_agent_predictor::predict_read(axi_mon_read_item item, axi_agent_exp_item exp);
  int unsigned bus_bytes = cfg.m_data_width / 8;

  for (int unsigned n = 0; n <= item.m_arlen; n++) begin
    addr_t                    beat_addr;
    int unsigned              lower, upper;
    bit [AxiMaxDataWidth-1:0] data = '0;
    bit [AxiMaxStrbWidth-1:0] lanes = '0;

    beat_lanes(item.m_araddr, item.m_arsize, item.m_arlen, item.m_arburst, bus_bytes, n, beat_addr,
               lower, upper);
    for (int unsigned lane = 0; lane < bus_bytes; lane++) begin
      if (lane >= lower && lane <= upper) begin
        data[8 * lane +: 8] = expected_byte(beat_addr - (beat_addr % bus_bytes) + lane);
        lanes[lane]         = 1'b1;
      end else if (cfg.m_sub_agent_cfg.m_zero_inactive_lanes) begin
        lanes[lane] = 1'b1;
      end
    end
    exp.m_rresp.push_back(AxiRespOkay);
    exp.m_ruser.push_back((exp.m_accepted != null) ? exp.m_accepted.m_policy.m_ruser : '0);
    exp.m_rdata.push_back(data);
    exp.m_rlanes.push_back(lanes);
  end
endfunction : predict_read
