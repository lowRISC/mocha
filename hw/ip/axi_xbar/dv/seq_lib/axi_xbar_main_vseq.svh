// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The constrained-random traffic of every host port at once, one transaction at a time on each.
// Each transaction goes to the address range of a device, or to an address range that no rule of
// the address map matches. Each host port starts with a read and a write to every device range and
// to one of those other ranges, in random order, then picks the range and the direction of each
// transaction at random.
// Every device port answers after a random latency, with random BUSER and RUSER.
//
// m_seq_cfg holds the knobs of the run, which the test hands over before the sequence starts.
class axi_xbar_main_vseq extends axi_xbar_base_vseq;
  `uvm_object_utils(axi_xbar_main_vseq)

  // A range of addresses: the first one, and the one after the last
  typedef struct {
    addr_t     lo;
    addr_end_t hi;
  } range_t;

  // Knobs of the run, set by the test
  axi_xbar_seq_cfg m_seq_cfg;

  // The address ranges of the rules of the address map that hold an address, and the address ranges
  // that no rule matches
  protected range_t m_dev_ranges[$];
  protected range_t m_holes[$];

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods
  // Fill m_dev_ranges and m_holes from the address map
  extern protected function void find_ranges();

  // Return the address range of a random device, or of a hole for unmapped_pct percent of the calls
  extern protected function range_t pick_range();

  // Send the transactions of host port host, one at a time
  extern protected task send_txns(int unsigned host);

  // Send one transaction from host port host to range, in direction dir
  extern protected task send_txn(int unsigned host, range_t range, txn_dir_e dir);
endclass : axi_xbar_main_vseq


function axi_xbar_main_vseq::new(string name = "");
  super.new(name);
endfunction : new

task axi_xbar_main_vseq::body();
  axi_sub_rsp_seq rsp_seq[NumDevices];

  `DV_CHECK_FATAL(m_seq_cfg != null, "The test has not handed over m_seq_cfg")
  find_ranges();

  // The device ports answer until every host port has had all its responses
  foreach (rsp_seq[i]) begin
    automatic int unsigned device = i;

    rsp_seq[device] = axi_sub_rsp_seq::type_id::create({"rsp_seq_", DeviceName[device]});
    `DV_CHECK_RANDOMIZE_FATAL(rsp_seq[device])
    rsp_seq[device].m_latency_max = m_seq_cfg.max_dev_latency;
    fork
      rsp_seq[device].start(m_dev_sqr[device], this);
    join_none
  end

  fork : isolation_fork
    begin
      foreach (m_host_sqr[i]) begin
        automatic int unsigned host = i;

        fork
          send_txns(host);
        join_none
      end
      wait fork;
    end
  join

  foreach (rsp_seq[i]) begin
    rsp_seq[i].stop();
  end
endtask : body

function void axi_xbar_main_vseq::find_ranges();
  axi_pkg::xbar_rule_64_t rules[$];
  addr_end_t              covered_to = '0;

  m_dev_ranges.delete();
  m_holes.delete();
  foreach (cfg.m_addr_map[i]) begin
    if (cfg.m_addr_map[i].start_addr < cfg.m_addr_map[i].end_addr) begin
      rules.push_back(cfg.m_addr_map[i]);
      m_dev_ranges.push_back('{cfg.m_addr_map[i].start_addr, cfg.m_addr_map[i].end_addr});
    end
  end
  rules.sort(r) with (r.start_addr);
  foreach (rules[i]) begin
    if (rules[i].start_addr > covered_to) begin
      m_holes.push_back('{addr_t'(covered_to), rules[i].start_addr});
    end
    if (rules[i].end_addr > covered_to) begin
      covered_to = rules[i].end_addr;
    end
  end
  if (covered_to < (addr_end_t'(1) << AxiMaxAddrWidth)) begin
    m_holes.push_back('{addr_t'(covered_to), addr_end_t'(1) << AxiMaxAddrWidth});
  end
endfunction : find_ranges

function axi_xbar_main_vseq::range_t axi_xbar_main_vseq::pick_range();
  if (m_holes.size() > 0 && $urandom_range(99) < m_seq_cfg.unmapped_pct) begin
    return m_holes[$urandom_range(m_holes.size() - 1)];
  end
  return m_dev_ranges[$urandom_range(m_dev_ranges.size() - 1)];
endfunction : pick_range

task axi_xbar_main_vseq::send_txns(int unsigned host);
  range_t      ranges[$] = m_dev_ranges;
  int unsigned order[$];

  if (m_holes.size() > 0) begin
    ranges.push_back(m_holes[$urandom_range(m_holes.size() - 1)]);
  end
  // A read and a write to each of these ranges, in random order: entry 2 * i + 1 is the write to
  // ranges[i]
  for (int unsigned i = 0; i < 2 * ranges.size(); i++) begin
    order.push_back(i);
  end
  order.shuffle();

  for (int unsigned n = 0; n < m_seq_cfg.num_txns; n++) begin
    if (n < order.size()) begin
      send_txn(host, ranges[order[n] / 2], (order[n] % 2) ? TxnWrite : TxnRead);
    end else begin
      send_txn(host, pick_range(), TxnAnyDir);
    end
  end
endtask : send_txns

task axi_xbar_main_vseq::send_txn(int unsigned host, range_t range, txn_dir_e dir);
  axi_xbar_txn_seq txn = axi_xbar_txn_seq::type_id::create("txn");

  txn.set_bus_properties(m_host_sqr[host].m_vif);
  txn.m_partial_strb_pct = m_seq_cfg.partial_strb_pct;
  txn.m_seq_cfg          = m_seq_cfg;
  txn.m_lo               = range.lo;
  txn.m_hi               = range.hi;
  txn.m_dir              = dir;
  `DV_CHECK_RANDOMIZE_FATAL(txn)
  txn.start(m_host_sqr[host], this);
endtask : send_txn
