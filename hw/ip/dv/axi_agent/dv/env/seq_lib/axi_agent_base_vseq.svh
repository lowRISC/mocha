// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Base self-test sequence with parallel random transfers. Delay a transfer while another in flight
// touches the same bytes, so read data remains predictable. Derived sequences add their own
// transfers. Manager drivers immediately reject items during reset, so wait for reset release and
// one clock edge before each transfer to prevent zero-time loops.

class axi_agent_base_vseq extends dv_base_vseq #(
    .CFG_T               (axi_agent_env_cfg),
    .COV_T               (axi_agent_env_cov),
    .VIRTUAL_SEQUENCER_T (axi_agent_virtual_sequencer)
  );
  `uvm_object_utils(axi_agent_base_vseq)

  typedef bit [AxiMaxAddrWidth-1:0] addr_t;

  // Parallel workers, each sending num_trans transfers
  int unsigned m_num_workers = 4;

  // Write percentage and random-strobe percentage
  int unsigned m_write_pct        = 50;
  int unsigned m_partial_strb_pct = 30;

  // Burst selection (see axi_agent_rand_req). m_long_pct selects INCR bursts over 16 beats.
  bit          m_allow_fixed = 1'b1;
  bit          m_allow_wrap  = 1'b1;
  bit          m_allow_lock  = 1'b0;
  int unsigned m_max_len     = 255;
  int unsigned m_long_pct    = 5;

  // The byte ranges of the transfers in flight
  local addr_t m_busy_lo[$];
  local addr_t m_busy_hi[$];

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods

  // Wait until reset is released and a clock edge has passed since, with the bus still out of reset
  // at that edge
  extern protected task wait_ready();

  // Return a random request with the knobs of this sequence
  extern protected function axi_agent_rand_req new_req();

  // Wait until no transfer in flight overlaps req, then mark its bytes busy, and the reverse
  extern protected task reserve(axi_agent_rand_req req);
  extern protected function void unreserve(axi_agent_rand_req req);

  // Send through the manager's axi_transfer_seq and return the sequence. Report a call made during
  // reset, whose transfer the drivers would drop.
  extern protected task send(input axi_agent_rand_req req, input bit is_write,
                             output axi_transfer_seq seq);

  // Reserve req's bytes, then send req once the bus is ready. A reset can start while the
  // reservation waits, so wait for the bus after it.
  extern protected task reserve_and_send(input axi_agent_rand_req req, input bit is_write,
                                         output axi_transfer_seq seq);

  // Send one random write or read, once the bus is out of reset
  extern protected task random_txn();

  // Send num_trans random transfers from each of m_num_workers workers, in parallel
  extern protected task run_workers();

  // Enough traffic to read previously written bytes regularly
  extern constraint num_trans_c;
endclass : axi_agent_base_vseq


function axi_agent_base_vseq::new(string name = "");
  super.new(name);
endfunction : new

task axi_agent_base_vseq::body();
  run_workers();
endtask : body

task axi_agent_base_vseq::wait_ready();
  // Reset is asserted between edges, so check it again at the edge
  do begin
    if (cfg.clk_rst_vif.rst_n !== 1'b1) begin
      wait (cfg.clk_rst_vif.rst_n === 1'b1);
    end
    @(posedge cfg.clk_rst_vif.clk);
  end while (cfg.clk_rst_vif.rst_n !== 1'b1);
endtask : wait_ready

function axi_agent_rand_req axi_agent_base_vseq::new_req();
  axi_agent_rand_req req = axi_agent_rand_req::type_id::create("req");

  req.set_bus(cfg);
  req.m_allow_fixed = m_allow_fixed;
  req.m_allow_wrap  = m_allow_wrap;
  req.m_allow_lock  = m_allow_lock;
  req.m_max_len     = m_max_len;
  req.m_long_pct    = m_long_pct;
  `DV_CHECK_RANDOMIZE_FATAL(req)
  return req;
endfunction : new_req

task axi_agent_base_vseq::reserve(axi_agent_rand_req req);
  addr_t lo, hi;

  req.get_range(lo, hi);
  forever begin
    bit busy = 1'b0;

    foreach (m_busy_lo[i]) begin
      if (lo <= m_busy_hi[i] && m_busy_lo[i] <= hi) begin
        busy = 1'b1;
        break;
      end
    end
    if (!busy) begin
      break;
    end
    @(posedge cfg.clk_rst_vif.clk);
  end
  m_busy_lo.push_back(lo);
  m_busy_hi.push_back(hi);
endtask : reserve

function void axi_agent_base_vseq::unreserve(axi_agent_rand_req req);
  addr_t lo, hi;

  req.get_range(lo, hi);
  foreach (m_busy_lo[i]) begin
    if (m_busy_lo[i] == lo && m_busy_hi[i] == hi) begin
      m_busy_lo.delete(i);
      m_busy_hi.delete(i);
      return;
    end
  end
endfunction : unreserve

task axi_agent_base_vseq::send(input axi_agent_rand_req req, input bit is_write,
                               output axi_transfer_seq seq);
  if (cfg.clk_rst_vif.rst_n !== 1'b1) begin
    `uvm_error(get_full_name(), $sformatf("A %0s to 0x%0h was sent during reset.",
                                          is_write ? "write" : "read", req.m_addr))
  end
  seq = axi_transfer_seq::type_id::create("seq");
  seq.set_bus_properties(p_sequencer.m_mgr_agent.get_vif());
  seq.m_partial_strb_pct = m_partial_strb_pct;
  `DV_CHECK_RANDOMIZE_WITH_FATAL(seq,
                                 m_write  == local::is_write;
                                 m_req.m_id     == local::req.m_id;
                                 m_req.m_addr   == local::req.m_addr;
                                 m_req.m_len    == local::req.m_len;
                                 m_req.m_size   == local::req.m_size;
                                 m_req.m_burst  == local::req.m_burst;
                                 m_req.m_lock   == local::req.m_lock;
                                 m_req.m_cache  == local::req.m_cache;
                                 m_req.m_prot   == local::req.m_prot;
                                 m_req.m_qos    == local::req.m_qos;
                                 m_req.m_region == local::req.m_region;
                                 m_req.m_user   == local::req.m_user;)
  seq.start(p_sequencer.m_mgr_sequencer);
endtask : send

task axi_agent_base_vseq::reserve_and_send(input axi_agent_rand_req req, input bit is_write,
                                           output axi_transfer_seq seq);
  reserve(req);
  wait_ready();
  send(req, is_write, seq);
  unreserve(req);
endtask : reserve_and_send

task axi_agent_base_vseq::random_txn();
  axi_transfer_seq seq;
  bit              is_write = ($urandom_range(0, 99) < m_write_pct);

  reserve_and_send(new_req(), is_write, seq);
endtask : random_txn

task axi_agent_base_vseq::run_workers();
  // Isolate wait fork to these workers
  fork
    begin
      for (int unsigned w = 0; w < m_num_workers; w++) begin
        fork
          begin
            for (int unsigned t = 0; t < num_trans; t++) begin
              random_txn();
            end
          end
        join_none
      end
      wait fork;
    end
  join
endtask : run_workers

constraint axi_agent_base_vseq::num_trans_c {
  num_trans inside {[30:50]};
}
