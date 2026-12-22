// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// AXI agent self-test scoreboard. Compare each transaction completed at the subordinate with what
// the predictor expects of it, per direction and ID, preserving same-ID order (AMBA AXI H.c A5.1).
// At test end, compare the subordinate's memory with the predictor's and require every transaction
// and every expectation to be paired.

class axi_agent_scoreboard extends dv_base_scoreboard #(
    .CFG_T(axi_agent_env_cfg),
    .COV_T(axi_agent_env_cov)
  );
  `uvm_component_utils(axi_agent_scoreboard)

  typedef bit [AxiMaxIdWidth-1:0]   id_t;
  typedef bit [AxiMaxAddrWidth-1:0] addr_t;

  // Reference model of the subordinate agent
  axi_agent_predictor m_predictor;

  // Transactions completed at the subordinate, and the predictor's expectations
  uvm_tlm_analysis_fifo #(axi_mon_item)       m_sub_txn_fifo;
  uvm_tlm_analysis_fifo #(axi_agent_exp_item) m_exp_fifo;

  // Expectations and subordinate completions not yet compared with each other, per direction (1 for
  // writes) and ID, oldest first
  local axi_agent_exp_item m_exp[2][id_t][$];
  local axi_mon_item       m_sub_done[2][id_t][$];

  // The scoreboard's own activity counts (see get_count)
  local int unsigned m_counts[string];

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void connect_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);
  extern function void check_phase(uvm_phase phase);
  extern function void report_phase(uvm_phase phase);

  // Class specific methods

  // Return a scoreboard activity count by name
  extern function int unsigned get_count(string name);

  extern local task process_sub_txns();
  extern local task process_exps();

  extern local function void count(string name, int unsigned n = 1);

  extern local function bit [AxiMaxDataWidth-1:0] low_bits(int unsigned width);

  extern local function bit is_write(axi_mon_item item);
  extern local function id_t get_id(axi_mon_item item);

  // Handle a transaction completed at the subordinate
  extern local function void on_sub_txn(axi_mon_item item);

  // Handle an expectation from the predictor
  extern local function void on_exp(axi_agent_exp_item exp);

  // Pair the expectations with the subordinate completions, and compare them
  extern local function void pair_exp(bit dir, id_t id);
  extern local function void compare_exp(axi_mon_item item, axi_agent_exp_item exp);
  extern local function void compare_write(axi_mon_write_item item, axi_agent_exp_item exp);
  extern local function void compare_read(axi_mon_read_item item, axi_agent_exp_item exp);

  // Compare the bytes that the predictor saw written with what the subordinate agent holds
  extern local function void check_memory();
endclass : axi_agent_scoreboard


function axi_agent_scoreboard::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_agent_scoreboard::build_phase(uvm_phase phase);
  super.build_phase(phase);

  m_sub_txn_fifo = new("m_sub_txn_fifo", this);
  m_exp_fifo     = new("m_exp_fifo", this);

  m_predictor     = axi_agent_predictor::type_id::create("m_predictor", this);
  m_predictor.cfg = cfg;
endfunction : build_phase

function void axi_agent_scoreboard::connect_phase(uvm_phase phase);
  super.connect_phase(phase);
  m_predictor.m_exp_port.connect(m_exp_fifo.analysis_export);
endfunction : connect_phase

task axi_agent_scoreboard::run_phase(uvm_phase phase);
  fork
    super.run_phase(phase);
    process_sub_txns();
    process_exps();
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

task axi_agent_scoreboard::process_sub_txns();
  forever begin
    axi_mon_item item;

    m_sub_txn_fifo.get(item);
    on_sub_txn(item);
  end
endtask : process_sub_txns

task axi_agent_scoreboard::process_exps();
  forever begin
    axi_agent_exp_item exp;

    m_exp_fifo.get(exp);
    on_exp(exp);
  end
endtask : process_exps

function void axi_agent_scoreboard::on_sub_txn(axi_mon_item item);
  bit  dir = is_write(item);
  id_t id = get_id(item);

  if (!cfg.en_scb) begin
    return;
  end

  m_sub_done[dir][id].push_back(item);
  pair_exp(dir, id);
endfunction : on_sub_txn

function void axi_agent_scoreboard::on_exp(axi_agent_exp_item exp);
  if (!cfg.en_scb) begin
    return;
  end

  m_exp[exp.m_is_write][exp.m_id].push_back(exp);
  pair_exp(exp.m_is_write, exp.m_id);
endfunction : on_exp

function void axi_agent_scoreboard::pair_exp(bit dir, id_t id);
  while (m_exp[dir].exists(id) && m_exp[dir][id].size() > 0 &&
         m_sub_done[dir].exists(id) && m_sub_done[dir][id].size() > 0) begin
    compare_exp(m_sub_done[dir][id].pop_front(), m_exp[dir][id].pop_front());
  end
endfunction : pair_exp

function void axi_agent_scoreboard::compare_exp(axi_mon_item item, axi_agent_exp_item exp);
  axi_txn_request_item req;
  axi_mon_write_item   witem;
  axi_mon_read_item    ritem;
  bit                  same;

  if (exp.m_accepted == null) begin
    `uvm_error(get_full_name(),
               $sformatf("%0s completed at the subordinate, whose agent never accepted it.",
                         item.convert2string()))
    return;
  end

  req = exp.m_accepted.m_req;
  if ($cast(witem, item)) begin
    same = (witem.m_awaddr === req.m_addr && witem.m_awlen === req.m_len &&
            witem.m_awsize === req.m_size && witem.m_awburst === req.m_burst &&
            witem.m_awlock === req.m_lock && witem.m_awcache === req.m_cache &&
            witem.m_awprot === req.m_prot && witem.m_awqos === req.m_qos &&
            witem.m_awregion === req.m_region &&
            (witem.m_awuser & low_bits(cfg.m_user_width)) ===
            (req.m_user & low_bits(cfg.m_user_width)));
  end else if ($cast(ritem, item)) begin
    same = (ritem.m_araddr === req.m_addr && ritem.m_arlen === req.m_len &&
            ritem.m_arsize === req.m_size && ritem.m_arburst === req.m_burst &&
            ritem.m_arlock === req.m_lock && ritem.m_arcache === req.m_cache &&
            ritem.m_arprot === req.m_prot && ritem.m_arqos === req.m_qos &&
            ritem.m_arregion === req.m_region &&
            (ritem.m_aruser & low_bits(cfg.m_user_width)) ===
            (req.m_user & low_bits(cfg.m_user_width)));
  end
  if (!same) begin
    `uvm_error(get_full_name(),
               $sformatf("The subordinate published the acceptance of %0s for %0s.",
                         exp.m_accepted.convert2string(), item.convert2string()))
  end
  // The subordinate answers from the defaults of its configuration, which ask for no error
  if (exp.m_accepted.m_policy.m_force_error) begin
    `uvm_error(get_full_name(),
               $sformatf({"The subordinate gave %0s the error policy %0s, which its ",
                          "configuration does not ask for."},
                         item.convert2string(), exp.m_accepted.m_policy.convert2string()))
  end

  if (witem != null) begin
    compare_write(witem, exp);
  end else if (ritem != null) begin
    compare_read(ritem, exp);
  end
endfunction : compare_exp

function void axi_agent_scoreboard::compare_write(axi_mon_write_item item, axi_agent_exp_item exp);
  count("writes_checked");

  // Every burst carries AxLEN + 1 beats (H.c A3.4.1), even one that ends in an error (A3.4.5)
  if (item.m_wdata.size() != int'(item.m_awlen) + 1) begin
    `uvm_error(get_full_name(),
               $sformatf("%0s at the subordinate carried %0d W beats, not AWLEN + 1.",
                         item.convert2string(), item.m_wdata.size()))
  end
  if (item.m_bresp !== exp.m_bresp) begin
    `uvm_error(get_full_name(),
               $sformatf("%0s at the subordinate was answered %0d, but %0d was expected (%0s).",
                         item.convert2string(), item.m_bresp, exp.m_bresp,
                         exp.m_accepted.convert2string()))
  end
  if ((item.m_buser & low_bits(cfg.m_buser_width)) !==
      (exp.m_buser & low_bits(cfg.m_buser_width))) begin
    `uvm_error(get_full_name(),
               $sformatf("%0s at the subordinate has BUSER 0x%0h, but its policy has 0x%0h.",
                         item.convert2string(), item.m_buser, exp.m_buser))
  end
endfunction : compare_write

function void axi_agent_scoreboard::compare_read(axi_mon_read_item item, axi_agent_exp_item exp);
  int unsigned bus_bytes = cfg.m_data_width / 8;

  count("reads_checked");

  if (item.m_rdata.size() != int'(item.m_arlen) + 1) begin
    `uvm_error(get_full_name(),
               $sformatf("%0s at the subordinate carried %0d R beats, not ARLEN + 1.",
                         item.convert2string(), item.m_rdata.size()))
  end
  for (int unsigned n = 0; n < item.m_rdata.size() && n < exp.m_rdata.size(); n++) begin
    addr_t       beat_addr;
    int unsigned lower, upper;

    if (item.m_rresp[n] !== exp.m_rresp[n]) begin
      `uvm_error(get_full_name(),
                 $sformatf({"R beat %0d of %0s at the subordinate has RRESP %0d, but %0d was ",
                            "expected (%0s)."},
                           n, item.convert2string(), item.m_rresp[n], exp.m_rresp[n],
                           exp.m_accepted.convert2string()))
    end
    if ((item.m_ruser[n] & low_bits(cfg.m_ruser_width)) !==
        (exp.m_ruser[n] & low_bits(cfg.m_ruser_width))) begin
      `uvm_error(get_full_name(),
                 $sformatf({"R beat %0d of %0s at the subordinate has RUSER 0x%0h, but its ",
                            "policy has 0x%0h."},
                           n, item.convert2string(), item.m_ruser[n], exp.m_ruser[n]))
    end

    beat_lanes(item.m_araddr, item.m_arsize, item.m_arlen, item.m_arburst, bus_bytes, n, beat_addr,
               lower, upper);
    for (int unsigned lane = 0; lane < bus_bytes; lane++) begin
      logic [7:0] value = item.m_rdata[n][8 * lane +: 8];
      bit [7:0]   exp_value = exp.m_rdata[n][8 * lane +: 8];

      if (!exp.m_rlanes[n][lane]) begin
        continue;
      end
      count("read_bytes_checked");
      if (value !== exp_value) begin
        `uvm_error(get_full_name(),
                   $sformatf({"R beat %0d of %0s has 0x%0h on %0s lane %0d (byte 0x%0h), but ",
                              "0x%0h was expected."},
                             n, item.convert2string(), value,
                             (lane >= lower && lane <= upper) ? "active" : "inactive", lane,
                             beat_addr - (beat_addr % bus_bytes) + lane, exp_value))
      end
    end
  end
endfunction : compare_read

function void axi_agent_scoreboard::check_memory();
  axi_mem_model_t mem = cfg.m_sub_agent_cfg.m_mem;
  bit [7:0]       written[addr_t];

  m_predictor.get_memory(written);

  // Every bus-written byte must match subordinate memory
  foreach (written[addr]) begin
    count("memory_bytes_compared");
    if (!mem.addr_exists(addr)) begin
      `uvm_error(get_full_name(),
                 $sformatf({"The bus wrote 0x%0h to address 0x%0h, but the memory has no such ",
                            "byte."},
                           written[addr], addr))
    end else if (mem.system_memory[addr] !== written[addr]) begin
      `uvm_error(get_full_name(),
                 $sformatf("Address 0x%0h holds 0x%0h, but the bus wrote 0x%0h there.", addr,
                           mem.system_memory[addr], written[addr]))
    end
  end

  // The base memory model maps only the bytes written (see Memory model in the README), so the
  // memory must hold no other byte
  foreach (mem.system_memory[addr]) begin
    if (!written.exists(addr)) begin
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
  axi_sub_txn open_accepts[$];

  super.check_phase(phase);

  if (!cfg.en_scb) begin
    return;
  end

  `DV_EOT_PRINT_TLM_FIFO_CONTENTS(axi_mon_item, m_sub_txn_fifo)
  `DV_EOT_PRINT_TLM_FIFO_CONTENTS(axi_agent_exp_item, m_exp_fifo)

  // Require all transactions and expectations to be paired
  foreach (m_sub_done[dir, id]) begin
    if (m_sub_done[dir][id].size() > 0) begin
      `uvm_error(get_full_name(),
                 $sformatf({"%0d transactions with ID 0x%0h at the subordinate, starting with ",
                            "%0s, got no expectation from the predictor."},
                           m_sub_done[dir][id].size(), id,
                           m_sub_done[dir][id][0].convert2string()))
    end
  end
  foreach (m_exp[dir, id]) begin
    if (m_exp[dir][id].size() > 0) begin
      `uvm_error(get_full_name(),
                 $sformatf({"The predictor made %0d expectations, starting with %0s, that no ",
                            "transaction at the subordinate matched."},
                           m_exp[dir][id].size(), m_exp[dir][id][0].convert2string()))
    end
  end

  m_predictor.get_open_accepts(open_accepts);
  if (open_accepts.size() > 0) begin
    `uvm_error(get_full_name(),
               $sformatf({"The subordinate accepted %0d transactions, starting with %0s, that ",
                          "never completed."},
                         open_accepts.size(), open_accepts[0].convert2string()))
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
            $sformatf({"Data width %0d, ID width %0d, address width %0d, USER width %0d, ",
                       "window 0x%0h to 0x%0h, X when idle %0b"},
                      cfg.m_data_width, cfg.m_id_width, cfg.m_addr_width, cfg.m_user_width,
                      cfg.m_addr_lo, cfg.m_addr_hi, cfg.m_drive_x_when_idle), UVM_LOW)
endfunction : report_phase
