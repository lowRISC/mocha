// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`uvm_analysis_imp_decl(_dn_req)
`uvm_analysis_imp_decl(_dn_txn)

// Check every access completed on the subordinate port of the DUT against the expectation of the
// predictor: the B response of a write, the R responses and data of a read, and that an SC strobes
// its whole word. Check that the manager port carries, in the same order, the read or the write
// that each access needs, and nothing for a failed SC:
// - with the request of the access, which AMBA AXI H.c A4.3.1 fixes for a Non-modifiable access,
//   except for the AxSIZE and AxLEN of an LR or SC, which may change if the bytes stay the same
// - with the bytes that the access writes to memory
// - requested no earlier than the end of the previous access and completed no later than the
//   access, since a Device Non-bufferable access is neither prefetched nor answered before its
//   final destination (A4.4.1)
class axi_riscv_atomics_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(axi_riscv_atomics_scoreboard)

  // Set by the environment before build_phase
  axi_riscv_atomics_env_cfg cfg;

  // Expectations from the predictor and accesses completed on the subordinate port of the DUT, one
  // of each per access
  uvm_tlm_analysis_fifo #(axi_riscv_atomics_exp_item) m_exp_fifo;
  uvm_tlm_analysis_fifo #(axi_mon_item)               m_up_txn_fifo;

  // Requests accepted and transactions completed on the manager port of the DUT
  uvm_analysis_imp_dn_req #(axi_mon_item, axi_riscv_atomics_scoreboard) m_dn_req_imp;
  uvm_analysis_imp_dn_txn #(axi_mon_item, axi_riscv_atomics_scoreboard) m_dn_txn_imp;

  // When each manager port transaction was requested, oldest first
  local realtime m_dn_req_times[$];

  // When the last access checked completed on the subordinate port
  local realtime m_last_done;

  // Expectations whose manager port transaction has not been seen yet, and manager port
  // transactions that no expectation has claimed yet, oldest first, with the times each access or
  // transaction started, that is the end of the previous access or the request of the transaction,
  // and completed
  local axi_riscv_atomics_exp_item m_exp_dn[$];
  local realtime                   m_exp_dn_times[$][2];
  local axi_mon_item               m_dn_txns[$];
  local realtime                   m_dn_times[$][2];

  // An expectation taken from its FIFO and still waiting for its access
  local axi_riscv_atomics_exp_item m_pending_exp;

  local int unsigned m_num_checked;
  local int unsigned m_num_checked_of_kind[axi_riscv_atomics_access_e];
  local int unsigned m_num_dn_reqs;
  local int unsigned m_num_dn_txns;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);
  extern function void check_phase(uvm_phase phase);

  // Class specific methods
  // Note when a request was accepted on the manager port of the DUT
  extern function void write_dn_req(axi_mon_item item);

  // Take a transaction completed on the manager port of the DUT
  extern function void write_dn_txn(axi_mon_item item);

  // Check an access against its expectation
  extern local function void check_access(axi_riscv_atomics_exp_item exp, axi_mon_item item);

  // Check each manager port transaction against the oldest expectation still waiting for one
  extern local function void match_dn();

  // Check a manager port transaction against the access that the expectation asks for
  //   exp_times: when the previous access and this one completed on the subordinate port
  //   dn_times:  when the transaction was requested and completed on the manager port
  extern local function void check_dn(axi_riscv_atomics_exp_item exp, realtime exp_times[2],
                                      axi_mon_item item, realtime dn_times[2]);
endclass : axi_riscv_atomics_scoreboard


function axi_riscv_atomics_scoreboard::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_riscv_atomics_scoreboard::build_phase(uvm_phase phase);
  m_exp_fifo    = new("m_exp_fifo", this);
  m_up_txn_fifo = new("m_up_txn_fifo", this);
  m_dn_req_imp  = new("m_dn_req_imp", this);
  m_dn_txn_imp  = new("m_dn_txn_imp", this);
endfunction : build_phase

task axi_riscv_atomics_scoreboard::run_phase(uvm_phase phase);
  forever begin
    axi_mon_item item;

    m_exp_fifo.get(m_pending_exp);
    m_up_txn_fifo.get(item);
    check_access(m_pending_exp, item);
    m_pending_exp = null;
  end
endtask : run_phase

function void axi_riscv_atomics_scoreboard::check_phase(uvm_phase phase);
  axi_riscv_atomics_access_e kind;

  if (m_pending_exp != null || !m_exp_fifo.is_empty() || !m_up_txn_fifo.is_empty()) begin
    `uvm_error("access", $sformatf("%0d expectations and %0d accesses left unchecked",
                                   m_exp_fifo.used() + (m_pending_exp != null),
                                   m_up_txn_fifo.used()))
  end
  if (m_num_checked != cfg.m_num_accesses) begin
    `uvm_error("access", $sformatf("Checked %0d accesses, the test sent %0d", m_num_checked,
                                   cfg.m_num_accesses))
  end
  kind = kind.first();
  do begin
    int unsigned checked = m_num_checked_of_kind.exists(kind) ? m_num_checked_of_kind[kind] : 0;
    int unsigned sent    = cfg.m_num_of_kind.exists(kind) ? cfg.m_num_of_kind[kind] : 0;

    if (checked != sent) begin
      `uvm_error("access", $sformatf("Checked %0d accesses of kind %0s, the test sent %0d",
                                     checked, kind.name(), sent))
    end
    kind = kind.next();
  end while (kind != kind.first());
  if (m_exp_dn.size() > 0 || m_dn_txns.size() > 0) begin
    `uvm_error("dn_access", $sformatf({"%0d accesses with no transaction on the manager port, ",
                                       "%0d transactions there for no access"},
                                      m_exp_dn.size(), m_dn_txns.size()))
  end
  if (m_num_dn_reqs != m_num_dn_txns) begin
    `uvm_error("dn_access", $sformatf("%0d requests accepted on the manager port, %0d completed",
                                      m_num_dn_reqs, m_num_dn_txns))
  end
endfunction : check_phase

function void axi_riscv_atomics_scoreboard::write_dn_req(axi_mon_item item);
  m_num_dn_reqs++;
  m_dn_req_times.push_back($realtime);
endfunction : write_dn_req

function void axi_riscv_atomics_scoreboard::write_dn_txn(axi_mon_item item);
  realtime req_time = $realtime;

  if (m_dn_req_times.size() > 0) begin
    req_time = m_dn_req_times.pop_front();
  end
  m_num_dn_txns++;
  m_dn_txns.push_back(item);
  m_dn_times.push_back('{req_time, $realtime});
  match_dn();
endfunction : write_dn_txn

function void axi_riscv_atomics_scoreboard::check_access(axi_riscv_atomics_exp_item exp,
                                                         axi_mon_item item);
  axi_mon_write_item witem;
  axi_mon_read_item  ritem;
  if (id_t'(item.get_id()) != exp.m_id || addr_t'(item.get_addr()) != exp.m_addr) begin
    `uvm_fatal("access", $sformatf("Expectation for %0s paired with %0s", exp.convert2string(),
                                   item.convert2string()))
  end

  if ($cast(witem, item)) begin
    if (witem.m_bresp !== exp.m_bresp) begin
      `uvm_error("access", $sformatf("%0s: BRESP 0x%0h, expected 0x%0h", exp.convert2string(),
                                     witem.m_bresp, exp.m_bresp))
    end
    // An SC writes its whole word or doubleword (RISC-V A extension), so the testbench strobes it
    if (exp.m_kind == AccessSc) begin
      addr_t       beat_addr;
      int unsigned lower, upper;

      axi_beat_lanes(witem.m_awaddr, witem.m_awsize, witem.m_awlen, witem.m_awburst,
                     cfg.m_bus_bytes, 0, beat_addr, lower, upper);
      for (int unsigned lane = lower; lane <= upper; lane++) begin
        if (witem.m_wstrb[0][lane] !== 1'b1) begin
          `uvm_error("access", $sformatf("%0s: WSTRB 0x%0h leaves a byte of the SC unwritten",
                                         exp.convert2string(), witem.m_wstrb[0]))
          break;
        end
      end
    end
  end else if ($cast(ritem, item)) begin
    if (ritem.m_rdata.size() != exp.m_rdata.size()) begin
      `uvm_error("access", $sformatf("%0s: %0d R beats, expected %0d", exp.convert2string(),
                                     ritem.m_rdata.size(), exp.m_rdata.size()))
    end
    for (int unsigned n = 0; n < ritem.m_rdata.size() && n < exp.m_rdata.size(); n++) begin
      bit [AxiMaxDataWidth-1:0] mask = '0;

      if (ritem.m_rresp[n] !== exp.m_rresp[n]) begin
        `uvm_error("access", $sformatf("%0s: RRESP 0x%0h on beat %0d, expected 0x%0h",
                                       exp.convert2string(), ritem.m_rresp[n], n,
                                       exp.m_rresp[n]))
      end
      for (int unsigned lane = 0; lane < cfg.m_bus_bytes; lane++) begin
        if (exp.m_rlanes[n][lane]) begin
          mask[8 * lane +: 8] = 8'hff;
        end
      end
      if ((ritem.m_rdata[n] & mask) !== exp.m_rdata[n]) begin
        `uvm_error("access", $sformatf("%0s: RDATA 0x%0h on beat %0d, expected 0x%0h",
                                       exp.convert2string(), ritem.m_rdata[n] & mask, n,
                                       exp.m_rdata[n]))
      end
    end
  end

  if (exp.m_dn != DnNone) begin
    m_exp_dn.push_back(exp);
    m_exp_dn_times.push_back('{m_last_done, $realtime});
    match_dn();
  end
  if (m_num_checked_of_kind.exists(exp.m_kind)) begin
    m_num_checked_of_kind[exp.m_kind]++;
  end else begin
    m_num_checked_of_kind[exp.m_kind] = 1;
  end
  m_num_checked++;
  m_last_done = $realtime;
endfunction : check_access

function void axi_riscv_atomics_scoreboard::match_dn();
  while (m_exp_dn.size() > 0 && m_dn_txns.size() > 0) begin
    check_dn(m_exp_dn.pop_front(), m_exp_dn_times.pop_front(), m_dn_txns.pop_front(),
             m_dn_times.pop_front());
  end
endfunction : match_dn

function void axi_riscv_atomics_scoreboard::check_dn(axi_riscv_atomics_exp_item exp,
                                                     realtime exp_times[2], axi_mon_item item,
                                                     realtime dn_times[2]);
  axi_mon_write_item         witem;
  axi_mon_read_item          ritem;
  logic [AxiLenWidth-1:0]    len;
  logic [AxiSizeWidth-1:0]   size;
  logic [AxiBurstWidth-1:0]  burst;
  logic                      lock;
  logic [AxiCacheWidth-1:0]  cache;
  logic [AxiProtWidth-1:0]   prot;
  logic [AxiRegionWidth-1:0] region;
  bit                        same_request;
  bit [7:0]                  bytes[addr_t];

  // The checks of the request and of its times hold for a Device Non-bufferable access only
  if (exp.m_cache != '0) begin
    `uvm_fatal("dn_access", $sformatf({"%0s: AxCACHE 0x%0h, the scoreboard models Device ",
                                       "Non-bufferable accesses only"},
                                      exp.convert2string(), exp.m_cache))
  end

  if ($cast(witem, item)) begin
    {len, size, burst, lock} = {witem.m_awlen, witem.m_awsize, witem.m_awburst, witem.m_awlock};
    {cache, prot, region}    = {witem.m_awcache, witem.m_awprot, witem.m_awregion};
    foreach (witem.m_wdata[n]) begin
      addr_t       beat_addr;
      int unsigned lower, upper;

      axi_beat_lanes(witem.m_awaddr, witem.m_awsize, witem.m_awlen, witem.m_awburst,
                     cfg.m_bus_bytes, n, beat_addr, lower, upper);
      for (int unsigned lane = lower; lane <= upper; lane++) begin
        if (witem.m_wstrb[n][lane]) begin
          bytes[beat_addr - (beat_addr % cfg.m_bus_bytes) + lane] = witem.m_wdata[n][8 * lane +: 8];
        end
      end
    end
  end else if ($cast(ritem, item)) begin
    {len, size, burst, lock} = {ritem.m_arlen, ritem.m_arsize, ritem.m_arburst, ritem.m_arlock};
    {cache, prot, region}    = {ritem.m_arcache, ritem.m_arprot, ritem.m_arregion};
  end

  if ((witem != null) != (exp.m_dn == DnWrite)) begin
    `uvm_error("dn_access", $sformatf("%0s: the manager port carries %0s, expected %0s",
                                      exp.convert2string(), item.convert2string(),
                                      (exp.m_dn == DnWrite) ? "a write" : "a read"))
    return;
  end
  if (dn_times[0] < exp_times[0]) begin
    `uvm_error("dn_access", $sformatf({"%0s: the manager port requested %0s at %0t, before the ",
                                       "previous access ended at %0t"},
                                      exp.convert2string(), item.convert2string(), dn_times[0],
                                      exp_times[0]))
  end
  if (dn_times[1] > exp_times[1]) begin
    `uvm_error("dn_access", $sformatf("%0s completed at %0t, before %0s at %0t",
                                      exp.convert2string(), exp_times[1], item.convert2string(),
                                      dn_times[1]))
  end

  // The adapter is the subordinate that monitors exclusive accesses, and the memory behind it need
  // not support them (PULP documentation), so the AxLOCK of an LR or SC is left free
  same_request = addr_t'(item.get_addr()) == exp.m_addr && burst === exp.m_burst &&
                 cache === exp.m_cache && prot === exp.m_prot && region === exp.m_region;
  if (exp.m_lock) begin
    same_request &= ((addr_t'(len) + 1) << size) === ((addr_t'(exp.m_len) + 1) << exp.m_size);
  end else begin
    same_request &= len === exp.m_len && size === exp.m_size && lock === 1'b0;
  end
  if (!same_request) begin
    `uvm_error("dn_access", $sformatf({"%0s: the manager port carries %0s with AxLOCK %0b, ",
                                       "AxCACHE 0x%0h, AxPROT 0x%0h and AxREGION 0x%0h"},
                                      exp.convert2string(), item.convert2string(), lock, cache,
                                      prot, region))
  end

  if (witem != null) begin
    foreach (exp.m_mem_bytes[addr]) begin
      if (!bytes.exists(addr) || bytes[addr] != exp.m_mem_bytes[addr]) begin
        `uvm_error("dn_access", $sformatf("%0s: byte at 0x%0h written as %0s, expected 0x%0h",
                                          exp.convert2string(), addr,
                                          bytes.exists(addr) ? $sformatf("0x%0h", bytes[addr]) :
                                                               "nothing",
                                          exp.m_mem_bytes[addr]))
      end
    end
    foreach (bytes[addr]) begin
      if (!exp.m_mem_bytes.exists(addr)) begin
        `uvm_error("dn_access", $sformatf("%0s: byte at 0x%0h written as 0x%0h, expected none",
                                          exp.convert2string(), addr, bytes[addr]))
      end
    end
  end
endfunction : check_dn
