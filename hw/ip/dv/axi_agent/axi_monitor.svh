// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Passive AXI transaction monitor. Snoops the five axi_*_if mon_cb clocking
// blocks and rebuilds whole transactions: AW+W are paired in AW order, B/R are
// matched to their request by ID. Completed transactions go out on m_transaction_port
// (a write completes at B, a read at RLAST). The AXI interfaces are set by the
// agent via the axi_monitor's set_interfaces() function.

class axi_monitor extends uvm_monitor;
  `uvm_component_utils(axi_monitor)

  local virtual axi_write_request_if  m_aw_vif;
  local virtual axi_write_data_if     m_w_vif;
  local virtual axi_write_response_if m_b_vif;
  local virtual axi_read_request_if   m_ar_vif;
  local virtual axi_read_data_if      m_r_vif;
  local virtual clk_rst_if            m_clk_rst_vif;   // shared ACLK/ARESETn

  // Publish requests at AW or AR handshakes with request fields only, responses at each B or R
  // handshake with fields collected so far, and complete transactions at B or last R handshakes.
  // Publish copies that the monitor never modifies.
  uvm_analysis_port #(axi_mon_item) m_request_port;
  uvm_analysis_port #(axi_mon_item) m_response_port;
  uvm_analysis_port #(axi_mon_item) m_transaction_port;

  // Write requests/data awaiting their counterpart on the other write channel.
  protected axi_mon_write_item aw_pending_q[$];
  protected axi_mon_write_item w_pending_q[$];

  // W burst being collected, from its first beat to WLAST
  protected axi_mon_write_item w_burst;

  // Outstanding (merged) requests awaiting their response, keyed by AXI ID.
  protected axi_mon_write_item write_q_by_id [axi_id_t][$];
  protected axi_mon_read_item  read_q_by_id  [axi_id_t][$];

  extern function new(string name, uvm_component parent);

  // Set the five channel interfaces and the shared clock/reset. This must be called in the
  // build_phase, and can only run once.
  extern function void set_interfaces(virtual axi_write_request_if  aw_vif,
                                      virtual axi_write_data_if     w_vif,
                                      virtual axi_write_response_if b_vif,
                                      virtual axi_read_request_if   ar_vif,
                                      virtual axi_read_data_if      r_vif,
                                      virtual clk_rst_if            clk_rst_vif);

  extern task run_phase(uvm_phase phase);

  // Report writes left unfinished at the end of the test (AMBA AXI H.c A3.3, A3.4.1): AW requests
  // with no complete W burst, W bursts that no AW followed, a W burst that never reached WLAST and
  // writes with no B response
  extern function void check_phase(uvm_phase phase);

  // Drop every partially-observed transaction. Called by run_phase once a reset has stopped the
  // collectors.
  extern protected function void cleanup_queues();

  // One collector per channel, run concurrently by run_phase. Together they pair AW with W and
  // match B/R to their request by ID, so the B and R collectors are the ones that complete a
  // transaction and publish it on m_transaction_port.
  //
  // Each collector reports a sampled X/Z as MON_X. The items are 4-state so an unknown does reach
  // the scoreboard, but it cannot be caught there: `!==` reports two X sides as identical, so an
  // undriven signal seen at both taps would compare equal. Only the fields the scoreboard compares
  // and the IDs it matches on are checked -- the attributes it ignores (lock, cache, prot, qos,
  // region, user) may legitimately be undriven in a given configuration.
  extern protected task collect_aw_channel();
  extern protected task collect_w_channel();
  extern protected task collect_b_channel();
  extern protected task collect_ar_channel();
  extern protected task collect_r_channel();

  // Return a copy of req with the AW attributes from aw_item merged in.
  extern protected function axi_mon_write_item merge_aw(axi_mon_write_item req,
                                                        axi_mon_write_item aw_item);

  // Mask active data bits: strobed W lanes or the next beat's lanes for the oldest read with ID id
  // (all lanes if no read matches). Other lanes may be X (AMBA AXI H.c A3.2.2, A3.4.4).
  extern protected function logic [AxiMaxDataWidth-1:0] w_data_mask(
      logic [AxiMaxStrbWidth-1:0] strb);
  extern protected function logic [AxiMaxDataWidth-1:0] r_data_mask(axi_id_t id);

  // Mask the low width bits, which the configured bus carries; the other bits of a maximum-width
  // signal may be undriven
  extern protected function logic [AxiMaxDataWidth-1:0] in_use(int unsigned width);
endclass : axi_monitor

function axi_monitor::new(string name, uvm_component parent);
  super.new(name, parent);
  m_request_port     = new("m_request_port", this);
  m_response_port    = new("m_response_port", this);
  m_transaction_port = new("m_transaction_port", this);
endfunction : new

function void axi_monitor::set_interfaces(virtual axi_write_request_if  aw_vif,
                                          virtual axi_write_data_if     w_vif,
                                          virtual axi_write_response_if b_vif,
                                          virtual axi_read_request_if   ar_vif,
                                          virtual axi_read_data_if      r_vif,
                                          virtual clk_rst_if            clk_rst_vif);
  if (aw_vif == null || w_vif == null || b_vif == null ||
      ar_vif == null || r_vif == null || clk_rst_vif == null) begin
    `uvm_fatal(get_full_name(), "Cannot call set_interfaces: not every interface was supplied.")
    return;
  end

  // Nothing else writes these handles, so any one of them being set means we have already run.
  if (m_aw_vif != null || m_w_vif != null || m_b_vif != null ||
      m_ar_vif != null || m_r_vif != null || m_clk_rst_vif != null) begin
    `uvm_fatal(get_full_name(), "Cannot call set_interfaces: the interfaces are already set.")
    return;
  end

  m_aw_vif      = aw_vif;
  m_w_vif       = w_vif;
  m_b_vif       = b_vif;
  m_ar_vif      = ar_vif;
  m_r_vif       = r_vif;
  m_clk_rst_vif = clk_rst_vif;
endfunction : set_interfaces

task axi_monitor::run_phase(uvm_phase phase);
  forever begin
    wait (m_clk_rst_vif.rst_n);

    fork : isolation_fork
      begin
        fork
          wait (!m_clk_rst_vif.rst_n);

          collect_aw_channel();
          collect_w_channel();
          collect_b_channel();
          collect_ar_channel();
          collect_r_channel();
        join_any

        disable fork;
      end
    join

    cleanup_queues();
  end
endtask : run_phase

function void axi_monitor::check_phase(uvm_phase phase);
  super.check_phase(phase);
  if (aw_pending_q.size() > 0) begin
    `uvm_error("MON_W",
               $sformatf("%0d AW(s) with no complete W burst, the first with ID %0h address %0h",
                         aw_pending_q.size(), aw_pending_q[0].m_awid, aw_pending_q[0].m_awaddr))
  end
  if (w_pending_q.size() > 0) begin
    `uvm_error("MON_W",
               $sformatf("%0d W burst(s) never followed by an AW, the first of %0d beat(s)",
                         w_pending_q.size(), w_pending_q[0].m_wdata.size()))
  end
  if (w_burst != null) begin
    `uvm_error("MON_W",
               $sformatf("W burst never ended by WLAST, after %0d beat(s)",
                         w_burst.m_wdata.size()))
  end
  foreach (write_q_by_id[id]) begin
    if (write_q_by_id[id].size() > 0) begin
      `uvm_error("MON_B",
                 $sformatf("%0d write(s) with ID %0h never answered by B, the first at address %0h",
                           write_q_by_id[id].size(), id, write_q_by_id[id][0].m_awaddr))
    end
  end
endfunction : check_phase

function void axi_monitor::cleanup_queues();
  aw_pending_q.delete();
  w_pending_q.delete();
  w_burst = null;
  write_q_by_id.delete();
  read_q_by_id.delete();
endfunction : cleanup_queues

task axi_monitor::collect_aw_channel();
  axi_mon_write_item tr;
  axi_mon_write_item w_tr;

  forever begin
    @(m_aw_vif.mon_cb);
    if (!(m_aw_vif.mon_cb.awvalid === 1'b1 && m_aw_vif.mon_cb.awready === 1'b1)) begin
      continue;
    end

    tr = axi_mon_write_item::type_id::create("aw_tr");

    tr.m_awid     = m_aw_vif.mon_cb.awid & in_use(m_aw_vif.id_w_width);
    tr.m_awaddr   = m_aw_vif.mon_cb.awaddr & in_use(m_aw_vif.addr_width);
    tr.m_awlen    = m_aw_vif.mon_cb.awlen;
    tr.m_awsize   = m_aw_vif.mon_cb.awsize;
    tr.m_awburst  = m_aw_vif.mon_cb.awburst;
    tr.m_awlock   = m_aw_vif.mon_cb.awlock;
    tr.m_awcache  = m_aw_vif.mon_cb.awcache;
    tr.m_awprot   = m_aw_vif.mon_cb.awprot;
    tr.m_awqos    = m_aw_vif.mon_cb.awqos;
    tr.m_awregion = m_aw_vif.mon_cb.awregion;
    tr.m_awuser   = m_aw_vif.mon_cb.awuser & in_use(m_aw_vif.user_req_width);

    if ($isunknown({tr.m_awid, tr.m_awaddr, tr.m_awlen, tr.m_awsize, tr.m_awburst})) begin
      `uvm_error("MON_X",
                 $sformatf("AW sampled with X/Z: id=%0h addr=%0h len=%0h size=%0h burst=%0h",
                           tr.m_awid, tr.m_awaddr, tr.m_awlen, tr.m_awsize, tr.m_awburst))
    end
    m_request_port.write(tr.item_clone());

    if (w_pending_q.size() > 0) begin
      w_tr = w_pending_q.pop_front();
      write_q_by_id[tr.m_awid].push_back(merge_aw(w_tr, tr));
    end else begin
      aw_pending_q.push_back(tr);
    end
    `uvm_info(get_full_name(),
              $sformatf("AW collected: ID=%0h Addr=%0h", tr.m_awid, tr.m_awaddr), UVM_HIGH)
  end
endtask : collect_aw_channel

task axi_monitor::collect_w_channel();
  axi_mon_write_item          aw_tr;
  logic [AxiMaxStrbWidth-1:0] wstrb;

  forever begin
    @(m_w_vif.mon_cb);
    if (!(m_w_vif.mon_cb.wvalid === 1'b1 && m_w_vif.mon_cb.wready === 1'b1)) begin
      continue;
    end

    if (w_burst == null) w_burst = axi_mon_write_item::type_id::create("w_burst");

    wstrb = m_w_vif.mon_cb.wstrb & in_use(m_w_vif.data_width / 8);
    w_burst.m_wdata.push_back(m_w_vif.mon_cb.wdata);
    w_burst.m_wstrb.push_back(wstrb);
    w_burst.m_wuser.push_back(m_w_vif.mon_cb.wuser & in_use(m_w_vif.user_data_width));

    if ($isunknown({wstrb, m_w_vif.mon_cb.wlast}) ||
        $isunknown(m_w_vif.mon_cb.wdata & w_data_mask(wstrb))) begin
      `uvm_error("MON_X",
                 $sformatf("W beat %0d sampled with X/Z: data=%0h strb=%0h last=%0b",
                           w_burst.m_wdata.size() - 1, m_w_vif.mon_cb.wdata, wstrb,
                           m_w_vif.mon_cb.wlast))
    end

    if (m_w_vif.mon_cb.wlast) begin
      if (aw_pending_q.size() > 0) begin
        aw_tr = aw_pending_q.pop_front();
        write_q_by_id[aw_tr.m_awid].push_back(merge_aw(w_burst, aw_tr));
      end else begin
        w_pending_q.push_back(w_burst);
      end

      `uvm_info(get_full_name(), "W burst collected", UVM_HIGH)
      w_burst = null;
    end
  end
endtask : collect_w_channel

task axi_monitor::collect_b_channel();
  axi_id_t id;
  axi_mon_write_item tr;
  logic [AxiRespWidth-1:0] resp;

  forever begin
    @(m_b_vif.mon_cb);
    if (!(m_b_vif.mon_cb.bvalid === 1'b1 && m_b_vif.mon_cb.bready === 1'b1)) begin
      continue;
    end

    id   = m_b_vif.mon_cb.bid & in_use(m_b_vif.id_w_width);
    resp = m_b_vif.mon_cb.bresp;
    if ($isunknown({id, resp})) begin
      `uvm_error("MON_X", $sformatf("B sampled with X/Z: id=%0h resp=%0h", id, resp))
    end
    if (write_q_by_id.exists(id) && write_q_by_id[id].size() > 0) begin
      axi_mon_item done;

      tr = write_q_by_id[id].pop_front();
      tr.m_bid      = id;
      tr.m_bresp    = resp;
      tr.m_buser    = m_b_vif.mon_cb.buser & in_use(m_b_vif.user_resp_width);
      `uvm_info(get_full_name(), $sformatf("FULL write complete: ID=%0h", id), UVM_HIGH)
      done = tr.item_clone();
      m_response_port.write(done);
      m_transaction_port.write(done);
    end else begin
      `uvm_error("MON_B", $sformatf("B response for unexpected ID: %0h", id))
    end
  end
endtask : collect_b_channel

task axi_monitor::collect_ar_channel();
  axi_mon_read_item tr;

  forever begin
    @(m_ar_vif.mon_cb);
    if (!(m_ar_vif.mon_cb.arvalid === 1'b1 && m_ar_vif.mon_cb.arready === 1'b1)) begin
      continue;
    end

    tr = axi_mon_read_item::type_id::create("ar_tr");

    tr.m_arid     = m_ar_vif.mon_cb.arid & in_use(m_ar_vif.id_r_width);
    tr.m_araddr   = m_ar_vif.mon_cb.araddr & in_use(m_ar_vif.addr_width);
    tr.m_arlen    = m_ar_vif.mon_cb.arlen;
    tr.m_arsize   = m_ar_vif.mon_cb.arsize;
    tr.m_arburst  = m_ar_vif.mon_cb.arburst;
    tr.m_arlock   = m_ar_vif.mon_cb.arlock;
    tr.m_arcache  = m_ar_vif.mon_cb.arcache;
    tr.m_arprot   = m_ar_vif.mon_cb.arprot;
    tr.m_arqos    = m_ar_vif.mon_cb.arqos;
    tr.m_arregion = m_ar_vif.mon_cb.arregion;
    tr.m_aruser   = m_ar_vif.mon_cb.aruser & in_use(m_ar_vif.user_req_width);

    if ($isunknown({tr.m_arid, tr.m_araddr, tr.m_arlen, tr.m_arsize, tr.m_arburst})) begin
      `uvm_error("MON_X",
                 $sformatf("AR sampled with X/Z: id=%0h addr=%0h len=%0h size=%0h burst=%0h",
                           tr.m_arid, tr.m_araddr, tr.m_arlen, tr.m_arsize, tr.m_arburst))
    end

    m_request_port.write(tr.item_clone());
    read_q_by_id[tr.m_arid].push_back(tr);
    `uvm_info(get_full_name(),
              $sformatf("AR collected: ID=%0h Addr=%0h", tr.m_arid, tr.m_araddr), UVM_HIGH)
  end
endtask : collect_ar_channel

task axi_monitor::collect_r_channel();
  axi_id_t id;
  axi_mon_read_item tr;
  logic [AxiRespWidth-1:0] resp;

  forever begin
    @(m_r_vif.mon_cb);
    if (!(m_r_vif.mon_cb.rvalid === 1'b1 && m_r_vif.mon_cb.rready === 1'b1)) begin
      continue;
    end

    id   = m_r_vif.mon_cb.rid & in_use(m_r_vif.id_r_width);
    resp = m_r_vif.mon_cb.rresp;
    // Error responses leave data unspecified (H.c A3.4.5)
    if ($isunknown({id, resp, m_r_vif.mon_cb.rlast}) ||
        (resp[1] === 1'b0 && $isunknown(m_r_vif.mon_cb.rdata & r_data_mask(id)))) begin
      `uvm_error("MON_X", $sformatf("R beat sampled with X/Z: id=%0h data=%0h resp=%0h last=%0b",
                                    id, m_r_vif.mon_cb.rdata, resp, m_r_vif.mon_cb.rlast))
    end
    if (read_q_by_id.exists(id) && read_q_by_id[id].size() > 0) begin
      tr = read_q_by_id[id][0];
      tr.m_rid = id;
      tr.m_rdata.push_back(m_r_vif.mon_cb.rdata);
      tr.m_rresp.push_back(resp);
      tr.m_ruser.push_back(m_r_vif.mon_cb.ruser &
                           in_use(m_r_vif.user_data_width + m_r_vif.user_resp_width));
      m_response_port.write(tr.item_clone());

      if (m_r_vif.mon_cb.rlast) begin
        axi_mon_item done;

        void'(read_q_by_id[id].pop_front());
        `uvm_info(get_full_name(), $sformatf("FULL read complete: ID=%0h", id), UVM_HIGH)
        done = tr.item_clone();
        m_transaction_port.write(done);
      end
    end else begin
      `uvm_error("MON_R", $sformatf("R data for unexpected ID: %0h", id))
    end
  end
endtask : collect_r_channel

function axi_mon_write_item axi_monitor::merge_aw(axi_mon_write_item req,
                                                  axi_mon_write_item aw_item);
  axi_mon_write_item write_item;
  uvm_object         obj;

  obj = req.clone();
  // A $cast from a null handle succeeds, so a failed clone would go unnoticed here.
  if (obj == null)             `uvm_fatal(get_full_name(), "clone() returned null.")
  if (!$cast(write_item, obj)) `uvm_fatal(get_full_name(), "Cannot cast the clone: wrong type?")

  write_item.m_awid     = aw_item.m_awid;
  write_item.m_awaddr   = aw_item.m_awaddr;
  write_item.m_awlen    = aw_item.m_awlen;
  write_item.m_awsize   = aw_item.m_awsize;
  write_item.m_awburst  = aw_item.m_awburst;
  write_item.m_awlock   = aw_item.m_awlock;
  write_item.m_awcache  = aw_item.m_awcache;
  write_item.m_awprot   = aw_item.m_awprot;
  write_item.m_awqos    = aw_item.m_awqos;
  write_item.m_awregion = aw_item.m_awregion;
  write_item.m_awuser   = aw_item.m_awuser;

  return write_item;
endfunction : merge_aw

function logic [AxiMaxDataWidth-1:0] axi_monitor::w_data_mask(logic [AxiMaxStrbWidth-1:0] strb);
  logic [AxiMaxDataWidth-1:0] mask = '0;

  for (int unsigned lane = 0; lane < AxiMaxStrbWidth; lane++) begin
    if (strb[lane] === 1'b1) begin
      mask[8 * lane +: 8] = 8'hff;
    end
  end
  return mask;
endfunction : w_data_mask

function logic [AxiMaxDataWidth-1:0] axi_monitor::in_use(int unsigned width);
  return (AxiMaxDataWidth'(1) << width) - 1;
endfunction : in_use

function logic [AxiMaxDataWidth-1:0] axi_monitor::r_data_mask(axi_id_t id);
  logic [AxiMaxDataWidth-1:0] mask = '0;
  axi_mon_read_item           tr;
  bit [AxiMaxAddrWidth-1:0]   addr;
  int unsigned                lower, upper;

  if (!read_q_by_id.exists(id) || read_q_by_id[id].size() == 0 ||
      $isunknown({read_q_by_id[id][0].m_araddr, read_q_by_id[id][0].m_arsize,
                  read_q_by_id[id][0].m_arlen, read_q_by_id[id][0].m_arburst})) begin
    return '1;
  end
  tr = read_q_by_id[id][0];
  axi_beat_lanes(tr.m_araddr, tr.m_arsize, tr.m_arlen, tr.m_arburst, m_r_vif.data_width / 8,
                 tr.m_rdata.size(), addr, lower, upper);
  for (int unsigned lane = lower; lane <= upper && lane < AxiMaxStrbWidth; lane++) begin
    mask[8 * lane +: 8] = 8'hff;
  end
  return mask;
endfunction : r_data_mask
