// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// One transaction on a host port of the DUT: a read or a write burst whose bytes all sit between
// m_lo and m_hi, with the burst type, length and strobes that the knobs allow, and random ID,
// AxCACHE, AxPROT, AxQOS and USER. It checks nothing: the scoreboard does.
//
// Set the fields below and call set_bus_properties() before randomizing it.
class axi_xbar_txn_seq extends axi_transfer_seq;
  `uvm_object_utils(axi_xbar_txn_seq)

  // Knobs of the run
  axi_xbar_seq_cfg m_seq_cfg;

  // The first byte that the transaction may access, and the byte after the last
  addr_t     m_lo;
  addr_end_t m_hi;

  // The direction of the transaction
  txn_dir_e m_dir = TxnAnyDir;

  // Where the transaction sits between m_lo and m_hi
  rand txn_place_e m_place;

  // The number of bytes of a beat and of the whole burst
  rand addr_end_t m_beat_bytes;
  rand addr_end_t m_burst_bytes;

  // The first byte that the burst accesses and the byte after the last
  rand addr_end_t m_first;
  rand addr_end_t m_end;

  // The direction of m_dir, and the mix of directions, burst types and lengths that the knobs ask
  // for, with no exclusive access
  constraint knobs_c {
    (m_dir == TxnRead) -> (m_write == 1'b0);
    (m_dir == TxnWrite) -> (m_write == 1'b1);
    (m_dir == TxnAnyDir) -> (m_write dist {1'b1 :/ m_seq_cfg.write_pct,
                                          1'b0 :/ 100 - m_seq_cfg.write_pct});
    m_req.m_burst dist {BurstFixed :/ m_seq_cfg.fixed_pct, BurstWrap :/ m_seq_cfg.wrap_pct,
                        BurstIncr :/ 100 - m_seq_cfg.fixed_pct - m_seq_cfg.wrap_pct};
    (m_req.m_burst == BurstIncr) -> (m_req.m_len < m_seq_cfg.max_incr_beats);
    m_req.m_lock == 1'b0;
  }

  constraint bytes_c {
    m_beat_bytes == addr_end_t'(1) << m_req.m_size;
    m_burst_bytes == (addr_end_t'(m_req.m_len) + 1) << m_req.m_size;
  }

  // The bytes that a burst accesses (AMBA AXI H.c A3.4.1) run from its address to the end of the
  // aligned container of its last beat for INCR, or of its only location for FIXED, and from its
  // wrap boundary over all its bytes for WRAP
  constraint footprint_c {
    (m_req.m_burst != BurstWrap) -> (m_first == m_req.m_addr);
    (m_req.m_burst == BurstWrap) -> (m_first == (addr_end_t'(m_req.m_addr) & ~(m_burst_bytes - 1)));
    (m_req.m_burst == BurstIncr) ->
      (m_end == (addr_end_t'(m_req.m_addr) & ~(m_beat_bytes - 1)) + m_burst_bytes);
    (m_req.m_burst == BurstFixed) ->
      (m_end == (addr_end_t'(m_req.m_addr) & ~(m_beat_bytes - 1)) + m_beat_bytes);
    (m_req.m_burst == BurstWrap) -> (m_end == m_first + m_burst_bytes);
  }

  // A quarter of the transactions access the first byte of their range, a quarter its last byte
  constraint range_c {
    m_first >= m_lo;
    m_end <= m_hi;
    m_place dist {PlaceFirst := 1, PlaceLast := 1, PlaceAnywhere := 2};
    (m_place == PlaceFirst) -> (m_first == m_lo);
    (m_place == PlaceLast) -> (m_end == m_hi);
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
endclass : axi_xbar_txn_seq


function axi_xbar_txn_seq::new(string name = "");
  super.new(name);
endfunction : new
