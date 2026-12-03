// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// AXI agent self-test scoreboard. Predict subordinate responses from accepted policies. Predict
// read data from an independent byte memory built from writes. Compare manager and subordinate
// observations per direction and ID, preserving same-ID order (AMBA AXI H.c A5.1). At test end,
// compare subordinate memory and require every transaction to be complete and paired.

class axi_agent_scoreboard extends dv_base_scoreboard #(
    .CFG_T(axi_agent_env_cfg),
    .COV_T(axi_agent_env_cov)
  );
  `uvm_component_utils(axi_agent_scoreboard)

  typedef bit [AxiMaxIdWidth-1:0]   id_t;
  typedef bit [AxiMaxAddrWidth-1:0] addr_t;

  // Monitored AW/AR requests and completed transactions at both ends, plus subordinate acceptance
  // records with policies
  uvm_tlm_analysis_fifo #(axi_mon_item) m_mgr_request_fifo;
  uvm_tlm_analysis_fifo #(axi_mon_item) m_mgr_txn_fifo;
  uvm_tlm_analysis_fifo #(axi_mon_item) m_sub_request_fifo;
  uvm_tlm_analysis_fifo #(axi_mon_item) m_sub_txn_fifo;
  uvm_tlm_analysis_fifo #(axi_sub_txn)  m_sub_accept_fifo;

  // Requests at each end that have not completed, per direction (1 for writes) and ID, oldest first
  local axi_mon_item m_mgr_open[2][id_t][$];
  local axi_mon_item m_sub_open[2][id_t][$];

  // Unanswered subordinate acceptances per direction and ID
  local axi_sub_txn m_accepts[2][id_t][$];

  // Unpaired completions from both ends, per direction and ID
  local axi_mon_item m_link_mgr[2][id_t][$];
  local axi_mon_item m_link_sub[2][id_t][$];

  // Reference memory, one entry per written byte
  local bit [7:0] m_ref[addr_t];

  // The scoreboard's own activity counts (see get_count)
  local int unsigned m_counts[string];

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);
  extern function void check_phase(uvm_phase phase);
  extern function void report_phase(uvm_phase phase);

  // Class specific methods

  // Return a scoreboard activity count by name
  extern function int unsigned get_count(string name);

  extern local task process_mgr_requests();
  extern local task process_mgr_txns();
  extern local task process_sub_requests();
  extern local task process_sub_txns();
  extern local task process_sub_accepts();

  extern local function void count(string name, int unsigned n = 1);

  extern local function bit [AxiMaxDataWidth-1:0] low_bits(int unsigned width);

  extern local function bit is_write(axi_mon_item item);
  extern local function id_t get_id(axi_mon_item item);

  // Close the oldest request at one end matching direction and ID. Report unmatched completions and
  // check beat count against AxLEN. is_sub selects the subordinate end.
  extern local function void close_request(bit is_sub, axi_mon_item item);

  // Handle a request or a completed transaction at the manager end
  extern local function void on_mgr_request(axi_mon_item item);
  extern local function void on_mgr_txn(axi_mon_item item);

  // Handle a request, an acceptance or a completed transaction at the subordinate end
  extern local function void on_sub_request(axi_mon_item item);
  extern local function void on_sub_accept(axi_sub_txn rec);
  extern local function void on_sub_txn(axi_mon_item item);

  // Predict and check a subordinate-agent completion from its accepted policy, then update
  // reference memory
  extern local function void check_agent_write(axi_mon_write_item item, axi_sub_txn rec);
  extern local function void check_agent_read(axi_mon_read_item item, axi_sub_txn rec);

  // Return the byte that the subordinate agent should read at addr
  extern local function bit [7:0] expected_byte(addr_t addr);

  // Pair and compare the completions at both ends
  extern local function void pair_link(bit dir, id_t id);
  extern local function void compare_link(axi_mon_item mgr_item, axi_mon_item sub_item);

  // Compare what the bus wrote with what the subordinate agent holds
  extern local function void check_memory();
endclass : axi_agent_scoreboard


function axi_agent_scoreboard::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_agent_scoreboard::build_phase(uvm_phase phase);
  super.build_phase(phase);

  m_mgr_request_fifo = new("m_mgr_request_fifo", this);
  m_mgr_txn_fifo     = new("m_mgr_txn_fifo", this);
  m_sub_request_fifo = new("m_sub_request_fifo", this);
  m_sub_txn_fifo     = new("m_sub_txn_fifo", this);
  m_sub_accept_fifo  = new("m_sub_accept_fifo", this);
endfunction : build_phase

task axi_agent_scoreboard::run_phase(uvm_phase phase);
  fork
    super.run_phase(phase);
    process_mgr_requests();
    process_mgr_txns();
    process_sub_requests();
    process_sub_txns();
    process_sub_accepts();
  join_none
endtask : run_phase

function void axi_agent_scoreboard::count(string name, int unsigned n = 1);
  if (!m_counts.exists(name)) begin
    m_counts[name] = 0;
  end
  m_counts[name] += n;
endfunction : count

function bit [AxiMaxDataWidth-1:0] axi_agent_scoreboard::low_bits(int unsigned width);
  return (AxiMaxDataWidth'(1) << width) - 1;
endfunction : low_bits

function bit axi_agent_scoreboard::is_write(axi_mon_item item);
  return item.get_dir() == AXI_WRITE;
endfunction : is_write

function axi_agent_scoreboard::id_t axi_agent_scoreboard::get_id(axi_mon_item item);
  return id_t'(item.get_id());
endfunction : get_id

task axi_agent_scoreboard::process_mgr_requests();
  forever begin
    axi_mon_item item;

    m_mgr_request_fifo.get(item);
    on_mgr_request(item);
  end
endtask : process_mgr_requests

task axi_agent_scoreboard::process_mgr_txns();
  forever begin
    axi_mon_item item;

    m_mgr_txn_fifo.get(item);
    on_mgr_txn(item);
  end
endtask : process_mgr_txns

task axi_agent_scoreboard::process_sub_requests();
  forever begin
    axi_mon_item item;

    m_sub_request_fifo.get(item);
    on_sub_request(item);
  end
endtask : process_sub_requests

task axi_agent_scoreboard::process_sub_txns();
  forever begin
    axi_mon_item item;

    m_sub_txn_fifo.get(item);
    on_sub_txn(item);
  end
endtask : process_sub_txns

task axi_agent_scoreboard::process_sub_accepts();
  forever begin
    axi_sub_txn rec;

    m_sub_accept_fifo.get(rec);
    on_sub_accept(rec);
  end
endtask : process_sub_accepts

function void axi_agent_scoreboard::close_request(bit is_sub, axi_mon_item item);
  bit                dir = is_write(item);
  id_t               id = get_id(item);
  string             where = is_sub ? "the subordinate" : "the manager";
  bit                found = 1'b0;
  axi_mon_write_item witem;
  axi_mon_read_item  ritem;

  if (is_sub) begin
    if (m_sub_open[dir].exists(id) && m_sub_open[dir][id].size() > 0) begin
      void'(m_sub_open[dir][id].pop_front());
      found = 1'b1;
    end
  end else begin
    if (m_mgr_open[dir].exists(id) && m_mgr_open[dir][id].size() > 0) begin
      void'(m_mgr_open[dir][id].pop_front());
      found = 1'b1;
    end
  end
  if (!found) begin
    `uvm_error(get_full_name(), $sformatf("%0s completed at %0s, which never saw its request.",
                                          item.convert2string(), where))
  end

  // Every burst carries AxLEN + 1 beats (H.c A3.4.1), even one that ends in an error (A3.4.5)
  if ($cast(witem, item) && witem.m_wdata.size() != int'(witem.m_awlen) + 1) begin
    `uvm_error(get_full_name(), $sformatf("%0s at %0s carried %0d W beats, not AWLEN + 1.",
                                          item.convert2string(), where, witem.m_wdata.size()))
  end
  if ($cast(ritem, item) && ritem.m_rdata.size() != int'(ritem.m_arlen) + 1) begin
    `uvm_error(get_full_name(), $sformatf("%0s at %0s carried %0d R beats, not ARLEN + 1.",
                                          item.convert2string(), where, ritem.m_rdata.size()))
  end

  // Count observed bursts over 16 beats and at the 256-beat INCR limit (H.c A3.4.1)
  if (is_sub) begin
    int unsigned beats = (witem != null) ? witem.m_wdata.size() : ritem.m_rdata.size();

    if (beats > 16) begin
      count(dir ? "long_writes" : "long_reads");
    end
    if (beats == 256) begin
      count(dir ? "max_len_writes" : "max_len_reads");
    end
  end
endfunction : close_request

function void axi_agent_scoreboard::on_mgr_request(axi_mon_item item);
  m_mgr_open[is_write(item)][get_id(item)].push_back(item);
endfunction : on_mgr_request

function void axi_agent_scoreboard::on_mgr_txn(axi_mon_item item);
  bit  dir = is_write(item);
  id_t id = get_id(item);

  close_request(1'b0, item);
  if (!cfg.en_scb) begin
    return;
  end

  m_link_mgr[dir][id].push_back(item);
  pair_link(dir, id);
endfunction : on_mgr_txn

function void axi_agent_scoreboard::on_sub_request(axi_mon_item item);
  m_sub_open[is_write(item)][get_id(item)].push_back(item);
endfunction : on_sub_request

function void axi_agent_scoreboard::on_sub_accept(axi_sub_txn rec);
  m_accepts[rec.m_is_write][id_t'(rec.m_req.m_id)].push_back(rec);
endfunction : on_sub_accept

function void axi_agent_scoreboard::on_sub_txn(axi_mon_item item);
  bit                dir = is_write(item);
  id_t               id = get_id(item);
  axi_sub_txn        rec;
  axi_mon_write_item witem;
  axi_mon_read_item  ritem;

  close_request(1'b1, item);

  if (m_accepts[dir].exists(id) && m_accepts[dir][id].size() > 0) begin
    rec = m_accepts[dir][id].pop_front();
  end else begin
    `uvm_error(get_full_name(),
               $sformatf("%0s completed at the subordinate, whose agent never accepted it.",
                         item.convert2string()))
  end
  if (!cfg.en_scb) begin
    return;
  end

  if (rec != null) begin
    axi_txn_request_item req = rec.m_req;
    bit                  same;

    if ($cast(witem, item)) begin
      same = (witem.m_awaddr === req.m_addr && witem.m_awlen === req.m_len &&
              witem.m_awsize === req.m_size && witem.m_awburst === req.m_burst &&
              witem.m_awlock === req.m_lock && witem.m_awcache === req.m_cache &&
              witem.m_awprot === req.m_prot && witem.m_awregion === req.m_region);
    end else if ($cast(ritem, item)) begin
      same = (ritem.m_araddr === req.m_addr && ritem.m_arlen === req.m_len &&
              ritem.m_arsize === req.m_size && ritem.m_arburst === req.m_burst &&
              ritem.m_arlock === req.m_lock && ritem.m_arcache === req.m_cache &&
              ritem.m_arprot === req.m_prot && ritem.m_arregion === req.m_region);
    end
    if (!same) begin
      `uvm_error(get_full_name(),
                 $sformatf("The subordinate published the acceptance of %0s for %0s.",
                           rec.convert2string(), item.convert2string()))
    end
  end

  if ($cast(witem, item)) begin
    if (rec != null) begin
      check_agent_write(witem, rec);
    end
  end else if ($cast(ritem, item)) begin
    if (rec != null) begin
      check_agent_read(ritem, rec);
    end
  end

  m_link_sub[dir][id].push_back(item);
  pair_link(dir, id);
endfunction : on_sub_txn

function bit [7:0] axi_agent_scoreboard::expected_byte(addr_t addr);
  if (m_ref.exists(addr)) begin
    return m_ref[addr];
  end
  return cfg.m_sub_agent_cfg.m_default_byte;
endfunction : expected_byte

function void axi_agent_scoreboard::check_agent_write(axi_mon_write_item item, axi_sub_txn rec);
  axi_sub_rsp_item policy = rec.m_policy;
  int unsigned     bus_bytes = cfg.m_data_width / 8;

  count("writes_checked");

  if (item.m_bresp[1:0] !== RespOkay) begin
    `uvm_error(get_full_name(),
               $sformatf({"%0s at the subordinate was answered %0d, but its policy (%0s) asks for ",
                          "OKAY."},
                         item.convert2string(), item.m_bresp, policy.convert2string()))
  end
  if ((item.m_buser & low_bits(cfg.m_sub_buser_width)) !==
      (policy.m_buser & low_bits(cfg.m_sub_buser_width))) begin
    `uvm_error(get_full_name(),
               $sformatf("%0s at the subordinate has BUSER 0x%0h, but its policy has 0x%0h.",
                         item.convert2string(), item.m_buser, policy.m_buser))
  end

  // Write the strobed bytes of each beat to the reference memory
  for (int unsigned n = 0; n < item.m_wdata.size(); n++) begin
    addr_t       beat_addr;
    int unsigned lower, upper;

    beat_lanes(item.m_awaddr, item.m_awsize, item.m_awlen, item.m_awburst, bus_bytes, n, beat_addr,
               lower, upper);
    for (int unsigned lane = lower; lane <= upper; lane++) begin
      if (item.m_wstrb[n][lane] === 1'b1) begin
        m_ref[beat_addr - (beat_addr % bus_bytes) + lane] = item.m_wdata[n][8 * lane +: 8];
      end
    end
  end
endfunction : check_agent_write

function void axi_agent_scoreboard::check_agent_read(axi_mon_read_item item, axi_sub_txn rec);
  axi_sub_agent_cfg sub_cfg = cfg.m_sub_agent_cfg;
  axi_sub_rsp_item  policy = rec.m_policy;
  int unsigned      bus_bytes = cfg.m_data_width / 8;

  count("reads_checked");

  for (int unsigned n = 0; n < item.m_rdata.size(); n++) begin
    addr_t       beat_addr;
    int unsigned lower, upper;

    if (item.m_rresp[n][1:0] !== RespOkay) begin
      `uvm_error(get_full_name(),
                 $sformatf({"R beat %0d of %0s at the subordinate has RRESP %0d, but OKAY was ",
                            "expected (policy %0s)."},
                           n, item.convert2string(), item.m_rresp[n], policy.convert2string()))
    end
    if ((item.m_ruser[n] & low_bits(cfg.m_sub_ruser_width)) !==
        (policy.m_ruser & low_bits(cfg.m_sub_ruser_width))) begin
      `uvm_error(get_full_name(),
                 $sformatf({"R beat %0d of %0s at the subordinate has RUSER 0x%0h, but its ",
                            "policy has 0x%0h."},
                           n, item.convert2string(), item.m_ruser[n], policy.m_ruser))
    end

    beat_lanes(item.m_araddr, item.m_arsize, item.m_arlen, item.m_arburst, bus_bytes, n, beat_addr,
               lower, upper);
    for (int unsigned lane = 0; lane < bus_bytes; lane++) begin
      addr_t      byte_addr = beat_addr - (beat_addr % bus_bytes) + lane;
      logic [7:0] value = item.m_rdata[n][8 * lane +: 8];
      bit [7:0]   exp_value;

      if (lane < lower || lane > upper) begin
        if (sub_cfg.m_zero_inactive_lanes && value !== 8'h00) begin
          `uvm_error(get_full_name(),
                     $sformatf("R beat %0d of %0s has 0x%0h on inactive lane %0d, not zero.", n,
                               item.convert2string(), value, lane))
        end
        continue;
      end
      exp_value = expected_byte(byte_addr);
      count("read_bytes_checked");
      if (value !== exp_value) begin
        `uvm_error(get_full_name(),
                   $sformatf("R beat %0d of %0s has 0x%0h for byte 0x%0h, but 0x%0h was expected.",
                             n, item.convert2string(), value, byte_addr, exp_value))
      end
    end
  end
endfunction : check_agent_read

function void axi_agent_scoreboard::pair_link(bit dir, id_t id);
  while (m_link_mgr[dir].exists(id) && m_link_mgr[dir][id].size() > 0 &&
         m_link_sub[dir].exists(id) && m_link_sub[dir][id].size() > 0) begin
    compare_link(m_link_mgr[dir][id].pop_front(), m_link_sub[dir][id].pop_front());
  end
endfunction : pair_link

function void axi_agent_scoreboard::compare_link(axi_mon_item mgr_item, axi_mon_item sub_item);
  int unsigned       bus_bytes = cfg.m_data_width / 8;
  string             what = mgr_item.convert2string();
  axi_mon_write_item mw, sw;
  axi_mon_read_item  mr, sr;

  if ($cast(mw, mgr_item)) begin
    if (!$cast(sw, sub_item)) begin
      `uvm_fatal(get_full_name(), "A write was paired with a read.")
    end
    // The monitors mask USER to its configured width, so it is compared whole
    if (sw.m_awaddr !== mw.m_awaddr || sw.m_awlen !== mw.m_awlen ||
        sw.m_awsize !== mw.m_awsize || sw.m_awburst !== mw.m_awburst ||
        sw.m_awlock !== mw.m_awlock || sw.m_awcache !== mw.m_awcache ||
        sw.m_awprot !== mw.m_awprot || sw.m_awqos !== mw.m_awqos ||
        sw.m_awregion !== mw.m_awregion || sw.m_awuser !== mw.m_awuser) begin
      `uvm_error(get_full_name(), $sformatf("The subordinate end saw %0s for %0s.",
                                            sw.convert2string(), what))
    end
    if (sw.m_wdata.size() != mw.m_wdata.size()) begin
      `uvm_error(get_full_name(), $sformatf("The subordinate end saw %0d W beats for %0s.",
                                            sw.m_wdata.size(), what))
    end else begin
      foreach (mw.m_wdata[n]) begin
        bit differs = ((sw.m_wstrb[n] & low_bits(bus_bytes)) !==
                       (mw.m_wstrb[n] & low_bits(bus_bytes))) ||
                      (sw.m_wuser[n] !== mw.m_wuser[n]);

        for (int unsigned lane = 0; lane < bus_bytes; lane++) begin
          if (mw.m_wstrb[n][lane] === 1'b1) begin
            differs |= (sw.m_wdata[n][8 * lane +: 8] !== mw.m_wdata[n][8 * lane +: 8]);
          end
        end
        if (differs) begin
          `uvm_error(get_full_name(), $sformatf("W beat %0d of %0s differs between the ends.", n,
                                                what))
        end
      end
    end
    if (mw.m_bresp !== sw.m_bresp || mw.m_buser !== sw.m_buser) begin
      `uvm_error(get_full_name(),
                 $sformatf("%0s got BRESP %0d BUSER 0x%0h, but the subordinate answered %0d 0x%0h.",
                           what, mw.m_bresp, mw.m_buser, sw.m_bresp, sw.m_buser))
    end
    count("link_writes_matched");
  end else begin
    if (!$cast(mr, mgr_item) || !$cast(sr, sub_item)) begin
      `uvm_fatal(get_full_name(), "A read was paired with a write.")
    end
    if (sr.m_araddr !== mr.m_araddr || sr.m_arlen !== mr.m_arlen ||
        sr.m_arsize !== mr.m_arsize || sr.m_arburst !== mr.m_arburst ||
        sr.m_arlock !== mr.m_arlock || sr.m_arcache !== mr.m_arcache ||
        sr.m_arprot !== mr.m_arprot || sr.m_arqos !== mr.m_arqos ||
        sr.m_arregion !== mr.m_arregion || sr.m_aruser !== mr.m_aruser) begin
      `uvm_error(get_full_name(), $sformatf("The subordinate end saw %0s for %0s.",
                                            sr.convert2string(), what))
    end
    if (sr.m_rdata.size() != mr.m_rdata.size()) begin
      `uvm_error(get_full_name(), $sformatf("The subordinate end sent %0d R beats for %0s.",
                                            sr.m_rdata.size(), what))
    end else begin
      foreach (mr.m_rdata[n]) begin
        addr_t       beat_addr;
        int unsigned lower, upper;
        bit          differs = (mr.m_rresp[n] !== sr.m_rresp[n]) ||
                               (mr.m_ruser[n] !== sr.m_ruser[n]);

        beat_lanes(mr.m_araddr, mr.m_arsize, mr.m_arlen, mr.m_arburst, bus_bytes, n, beat_addr,
                   lower, upper);
        for (int unsigned lane = lower; lane <= upper && sr.m_rresp[n][1] === 1'b0; lane++) begin
          differs |= (mr.m_rdata[n][8 * lane +: 8] !== sr.m_rdata[n][8 * lane +: 8]);
        end
        if (differs) begin
          `uvm_error(get_full_name(), $sformatf("R beat %0d of %0s differs between the ends.", n,
                                                what))
        end
      end
    end
    count("link_reads_matched");
  end
endfunction : compare_link

function void axi_agent_scoreboard::check_memory();
  axi_mem_model_t mem = cfg.m_sub_agent_cfg.m_mem;

  // Every bus-written byte must match subordinate memory
  foreach (m_ref[addr]) begin
    count("memory_bytes_compared");
    if (!mem.addr_exists(addr)) begin
      `uvm_error(get_full_name(),
                 $sformatf({"The bus wrote 0x%0h to address 0x%0h, but the memory has no such ",
                            "byte."},
                           m_ref[addr], addr))
    end else if (mem.system_memory[addr] !== m_ref[addr]) begin
      `uvm_error(get_full_name(),
                 $sformatf("Address 0x%0h holds 0x%0h, but the bus wrote 0x%0h there.", addr,
                           mem.system_memory[addr], m_ref[addr]))
    end
  end

  // Memory must contain only bus-written bytes
  foreach (mem.system_memory[addr]) begin
    if (!m_ref.exists(addr)) begin
      `uvm_error(get_full_name(),
                 $sformatf("Address 0x%0h holds 0x%0h, but no write on the bus touched it.", addr,
                           mem.system_memory[addr]))
    end
  end
endfunction : check_memory

function int unsigned axi_agent_scoreboard::get_count(string name);
  return m_counts.exists(name) ? m_counts[name] : 0;
endfunction : get_count

function void axi_agent_scoreboard::check_phase(uvm_phase phase);
  super.check_phase(phase);

  if (!cfg.en_scb) begin
    return;
  end

  `DV_EOT_PRINT_TLM_FIFO_CONTENTS(axi_mon_item, m_mgr_request_fifo)
  `DV_EOT_PRINT_TLM_FIFO_CONTENTS(axi_mon_item, m_mgr_txn_fifo)
  `DV_EOT_PRINT_TLM_FIFO_CONTENTS(axi_mon_item, m_sub_request_fifo)
  `DV_EOT_PRINT_TLM_FIFO_CONTENTS(axi_mon_item, m_sub_txn_fifo)
  `DV_EOT_PRINT_TLM_FIFO_CONTENTS(axi_sub_txn, m_sub_accept_fifo)

  // Require all requests to complete with B or last R
  for (int dir = 0; dir < 2; dir++) begin
    foreach (m_mgr_open[dir][id]) begin
      if (m_mgr_open[dir][id].size() > 0) begin
        `uvm_error(get_full_name(),
                   $sformatf({"%0d requests with ID 0x%0h, starting with %0s, are still open at ",
                              "the manager."},
                             m_mgr_open[dir][id].size(), id,
                             m_mgr_open[dir][id][0].convert2string()))
      end
    end
    foreach (m_sub_open[dir][id]) begin
      if (m_sub_open[dir][id].size() > 0) begin
        `uvm_error(get_full_name(),
                   $sformatf({"%0d requests with ID 0x%0h, starting with %0s, are still open at ",
                              "the subordinate."},
                             m_sub_open[dir][id].size(), id,
                             m_sub_open[dir][id][0].convert2string()))
      end
    end
  end

  // Require all transactions and acceptances to be paired
  for (int dir = 0; dir < 2; dir++) begin
    foreach (m_link_mgr[dir][id]) begin
      if (m_link_mgr[dir][id].size() > 0) begin
        `uvm_error(get_full_name(),
                   $sformatf({"%0d transactions with ID 0x%0h at the manager, starting with %0s, ",
                              "never reached the subordinate."},
                             m_link_mgr[dir][id].size(), id,
                             m_link_mgr[dir][id][0].convert2string()))
      end
    end
    foreach (m_link_sub[dir][id]) begin
      if (m_link_sub[dir][id].size() > 0) begin
        `uvm_error(get_full_name(),
                   $sformatf({"%0d transactions with ID 0x%0h at the subordinate, starting with ",
                              "%0s, never came from the manager."},
                             m_link_sub[dir][id].size(), id,
                             m_link_sub[dir][id][0].convert2string()))
      end
    end
    foreach (m_accepts[dir][id]) begin
      if (m_accepts[dir][id].size() > 0) begin
        `uvm_error(get_full_name(),
                   $sformatf({"The subordinate accepted %0d transactions with ID 0x%0h, starting ",
                              "with %0s, that never completed."},
                             m_accepts[dir][id].size(), id,
                             m_accepts[dir][id][0].convert2string()))
      end
    end
  end

  // Reject empty traffic runs that would pass without exercising checks
  if (get_count("writes_checked") == 0 || get_count("reads_checked") == 0) begin
    `uvm_error(get_full_name(),
               $sformatf({"The scoreboard saw %0d writes and %0d reads. A self-test that does ",
                          "not do both has checked nothing."},
                         get_count("writes_checked"), get_count("reads_checked")))
  end

  if (cfg.en_scb_mem_chk) begin
    check_memory();
  end
endfunction : check_phase

function void axi_agent_scoreboard::report_phase(uvm_phase phase);
  super.report_phase(phase);

  foreach (m_counts[name]) begin
    `uvm_info(get_full_name(), $sformatf("%0s is %0d", name, m_counts[name]), UVM_LOW)
  end
  `uvm_info(get_full_name(),
            $sformatf("Data width %0d, ID width %0d, X when idle %0b", cfg.m_data_width,
                      cfg.m_id_width, cfg.m_drive_x_when_idle), UVM_LOW)
endfunction : report_phase
