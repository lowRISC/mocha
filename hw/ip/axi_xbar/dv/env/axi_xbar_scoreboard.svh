// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`uvm_analysis_imp_decl(_dev_req)

// Check every transaction completed on a host port of the DUT against the expectation of the
// predictor:
// - a routed transaction appears on its device port with the same request and write data and the
//   ID of the expectation, and its host gets the B response, or the R beats, that the device gave,
//   no earlier than the device gave them
// - a transaction that no rule maps gets DECERR, on its B response or on each of its len + 1 R
//   beats, with known USER signals and read data, and appears on no device port
// Check that every request accepted on a device port completes there.
//
// The transactions of one host port, direction and ID complete in request order (AMBA AXI H.c
// A5.1), and the crossbar keeps that order across its device ports (PULP crossbar documentation,
// "Ordering and Stalls"), so each transaction pairs with the oldest expectation of its key.
class axi_xbar_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(axi_xbar_scoreboard)

  // A transaction completed on a port, and when
  typedef struct {
    axi_mon_item item;
    int unsigned port;
    realtime     done;
  } obs_t;

  // Set by the environment before build_phase
  axi_xbar_env_cfg cfg;

  // Expectations from the predictor
  uvm_analysis_imp #(axi_xbar_exp_item, axi_xbar_scoreboard) m_exp_imp;

  // Requests accepted on any device port
  uvm_analysis_imp_dev_req #(axi_mon_item, axi_xbar_scoreboard) m_dev_req_imp;

  // Transactions completed on each host port and on each device port
  uvm_tlm_analysis_fifo #(axi_mon_item) m_host_txn_fifo[NumHosts];
  uvm_tlm_analysis_fifo #(axi_mon_item) m_dev_txn_fifo[NumDevices];

  // The expectations waiting for their host transaction, by host port, direction and host ID, and
  // the routed ones waiting for their device transaction, by direction and device ID, oldest first
  local axi_xbar_exp_item m_host_exps[int unsigned][axi_dir_e][id_t][$];
  local axi_xbar_exp_item m_dev_exps[axi_dir_e][id_t][$];

  // The host and device transactions of a routed expectation, until it has both
  local obs_t m_host_obs[axi_xbar_exp_item];
  local obs_t m_dev_obs[axi_xbar_exp_item];

  // The number of expectations checked
  local int unsigned m_num_checked;

  // The number of requests accepted and of transactions completed on the device ports
  local int unsigned m_num_dev_reqs;
  local int unsigned m_num_dev_txns;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);
  extern function void check_phase(uvm_phase phase);

  // Class specific methods
  // Queue an expectation from the predictor
  extern function void write(axi_xbar_exp_item exp);

  // Count a request accepted on a device port
  extern function void write_dev_req(axi_mon_item item);

  // Take a transaction completed on host port host
  extern local function void take_host_txn(int unsigned host, axi_mon_item item);

  // Take a transaction completed on device port device
  extern local function void take_dev_txn(int unsigned device, axi_mon_item item);

  // Check the decode error of exp against the transaction on its host port
  extern local function void check_decode_err(axi_xbar_exp_item exp, axi_mon_item host_item);

  // Check a routed expectation once its host and device transactions have both completed
  extern local function void check_routed(axi_xbar_exp_item exp);

  // Report a request field that the device port carries with another value than the host port
  //
  //    name:  The expectation, for the report
  //    field: The name of the signal
  //    dev:   Its value on the device port
  //    host:  Its value on the host port
  extern local function void check_field(string name, string field,
                                         logic [AxiMaxReqUserWidth-1:0] dev,
                                         logic [AxiMaxReqUserWidth-1:0] host);

  // Return a mask of the bytes of beat n of read item that carry data
  extern local function bit [AxiMaxDataWidth-1:0] beat_mask(axi_mon_read_item item, int unsigned n);
endclass : axi_xbar_scoreboard


function axi_xbar_scoreboard::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_xbar_scoreboard::build_phase(uvm_phase phase);
  m_exp_imp     = new("m_exp_imp", this);
  m_dev_req_imp = new("m_dev_req_imp", this);
  foreach (m_host_txn_fifo[i]) begin
    m_host_txn_fifo[i] = new({"m_host_txn_fifo_", HostName[i]}, this);
  end
  foreach (m_dev_txn_fifo[i]) begin
    m_dev_txn_fifo[i] = new({"m_dev_txn_fifo_", DeviceName[i]}, this);
  end
endfunction : build_phase

task axi_xbar_scoreboard::run_phase(uvm_phase phase);
  foreach (m_host_txn_fifo[i]) begin
    automatic int unsigned host = i;

    fork
      forever begin
        axi_mon_item item;

        m_host_txn_fifo[host].get(item);
        take_host_txn(host, item);
      end
    join_none
  end
  foreach (m_dev_txn_fifo[i]) begin
    automatic int unsigned device = i;

    fork
      forever begin
        axi_mon_item item;

        m_dev_txn_fifo[device].get(item);
        take_dev_txn(device, item);
      end
    join_none
  end
endtask : run_phase

function void axi_xbar_scoreboard::check_phase(uvm_phase phase);
  int unsigned num_waiting = 0;

  foreach (m_host_exps[host, dir, id]) begin
    num_waiting += m_host_exps[host][dir][id].size();
  end
  if (num_waiting > 0) begin
    `uvm_error("txn", $sformatf("%0d requests on the host ports never completed", num_waiting))
  end
  num_waiting = 0;
  foreach (m_dev_exps[dir, id]) begin
    num_waiting += m_dev_exps[dir][id].size();
  end
  if (num_waiting > 0 || m_dev_obs.size() > 0) begin
    `uvm_error("txn", $sformatf({"%0d routed requests never completed on their device port, %0d ",
                                 "device transactions wait for their host transaction"},
                                num_waiting, m_dev_obs.size()))
  end
  if (m_host_obs.size() > 0) begin
    `uvm_error("txn", $sformatf("%0d host transactions wait for their device transaction",
                                m_host_obs.size()))
  end
  if (m_num_dev_reqs != m_num_dev_txns) begin
    `uvm_error("txn", $sformatf("%0d requests accepted on the device ports, %0d completed",
                                m_num_dev_reqs, m_num_dev_txns))
  end
  if (m_num_checked != cfg.m_num_txns) begin
    `uvm_error("txn", $sformatf("Checked %0d transactions, the test sent %0d", m_num_checked,
                                cfg.m_num_txns))
  end
endfunction : check_phase

function void axi_xbar_scoreboard::write(axi_xbar_exp_item exp);
  m_host_exps[exp.m_host][exp.m_dir][exp.m_id].push_back(exp);
  if (!exp.m_decode_err) begin
    m_dev_exps[exp.m_dir][exp.m_dev_id].push_back(exp);
  end
endfunction : write

function void axi_xbar_scoreboard::write_dev_req(axi_mon_item item);
  m_num_dev_reqs++;
endfunction : write_dev_req

function void axi_xbar_scoreboard::take_host_txn(int unsigned host, axi_mon_item item);
  axi_dir_e         dir = item.get_dir();
  id_t              id  = id_t'(item.get_id());
  axi_xbar_exp_item exp;

  if (!m_host_exps.exists(host) || !m_host_exps[host].exists(dir) ||
      !m_host_exps[host][dir].exists(id) || m_host_exps[host][dir][id].size() == 0) begin
    `uvm_fatal("txn", $sformatf("%0s completed on %0s with no request seen",
                                item.convert2string(), HostName[host]))
  end
  exp = m_host_exps[host][dir][id].pop_front();
  if (exp.m_decode_err) begin
    check_decode_err(exp, item);
    m_num_checked++;
    return;
  end
  m_host_obs[exp] = '{item, host, $realtime};
  if (m_dev_obs.exists(exp)) begin
    check_routed(exp);
  end
endfunction : take_host_txn

function void axi_xbar_scoreboard::take_dev_txn(int unsigned device, axi_mon_item item);
  axi_dir_e         dir = item.get_dir();
  id_t              id  = id_t'(item.get_id());
  axi_xbar_exp_item exp;

  m_num_dev_txns++;
  if (!m_dev_exps.exists(dir) || !m_dev_exps[dir].exists(id) || m_dev_exps[dir][id].size() == 0)
  begin
    `uvm_error("txn", $sformatf("%0s on %0s matches no routed request", item.convert2string(),
                                DeviceName[device]))
    return;
  end
  exp = m_dev_exps[dir][id].pop_front();
  m_dev_obs[exp] = '{item, device, $realtime};
  if (m_host_obs.exists(exp)) begin
    check_routed(exp);
  end
endfunction : take_dev_txn

function void axi_xbar_scoreboard::check_decode_err(axi_xbar_exp_item exp,
                                                    axi_mon_item host_item);
  axi_mon_write_item witem;
  axi_mon_read_item  ritem;
  string             name = exp.convert2string();

  if ($cast(witem, host_item)) begin
    if (witem.m_bresp !== RespDecerr || $isunknown(witem.m_buser)) begin
      `uvm_error("decode_err", $sformatf("%0s: BRESP 0x%0h and BUSER 0x%0h, expected DECERR",
                                         name, witem.m_bresp, witem.m_buser))
    end
  end else if ($cast(ritem, host_item)) begin
    if (ritem.m_rresp.size() != int'(ritem.m_arlen) + 1) begin
      `uvm_error("decode_err", $sformatf("%0s: %0d R beats, expected %0d", name,
                                         ritem.m_rresp.size(), int'(ritem.m_arlen) + 1))
    end
    foreach (ritem.m_rresp[n]) begin
      if (ritem.m_rresp[n] !== RespDecerr || $isunknown(ritem.m_ruser[n]) ||
          $isunknown(ritem.m_rdata[n] & beat_mask(ritem, n))) begin
        `uvm_error("decode_err", $sformatf({"%0s: R beat %0d is 0x%0h with RRESP 0x%0h and RUSER ",
                                            "0x%0h, expected known data with DECERR"},
                                           name, n, ritem.m_rdata[n] & beat_mask(ritem, n),
                                           ritem.m_rresp[n], ritem.m_ruser[n]))
      end
    end
  end
endfunction : check_decode_err

function void axi_xbar_scoreboard::check_routed(axi_xbar_exp_item exp);
  obs_t              host_obs = m_host_obs[exp];
  obs_t              dev_obs  = m_dev_obs[exp];
  axi_mon_write_item host_w, dev_w;
  axi_mon_read_item  host_r, dev_r;
  string             name     = exp.convert2string();

  m_host_obs.delete(exp);
  m_dev_obs.delete(exp);
  m_num_checked++;

  if (dev_obs.port != exp.m_device) begin
    `uvm_error("route", $sformatf("%0s reached %0s", name, DeviceName[dev_obs.port]))
  end
  if (host_obs.done < dev_obs.done) begin
    `uvm_error("route", $sformatf("%0s completed on the host port at %0t, before the device at %0t",
                                  name, host_obs.done, dev_obs.done))
  end

  if ($cast(host_w, host_obs.item) && $cast(dev_w, dev_obs.item)) begin
    check_field(name, "AWADDR", dev_w.m_awaddr, host_w.m_awaddr);
    check_field(name, "AWLEN", dev_w.m_awlen, host_w.m_awlen);
    check_field(name, "AWSIZE", dev_w.m_awsize, host_w.m_awsize);
    check_field(name, "AWBURST", dev_w.m_awburst, host_w.m_awburst);
    check_field(name, "AWLOCK", dev_w.m_awlock, host_w.m_awlock);
    check_field(name, "AWCACHE", dev_w.m_awcache, host_w.m_awcache);
    check_field(name, "AWPROT", dev_w.m_awprot, host_w.m_awprot);
    check_field(name, "AWQOS", dev_w.m_awqos, host_w.m_awqos);
    check_field(name, "AWREGION", dev_w.m_awregion, host_w.m_awregion);
    check_field(name, "AWUSER", dev_w.m_awuser, host_w.m_awuser);
    if (dev_w.m_wdata.size() != host_w.m_wdata.size()) begin
      `uvm_error("route", $sformatf("%0s: %0d W beats on the device port, %0d on the host port",
                                    name, dev_w.m_wdata.size(), host_w.m_wdata.size()))
    end
    for (int unsigned n = 0; n < dev_w.m_wdata.size() && n < host_w.m_wdata.size(); n++) begin
      bit [AxiMaxDataWidth-1:0] mask = '0;

      for (int unsigned lane = 0; lane < cfg.m_bus_bytes; lane++) begin
        if (host_w.m_wstrb[n][lane]) begin
          mask[8 * lane +: 8] = 8'hff;
        end
      end
      if (dev_w.m_wstrb[n] !== host_w.m_wstrb[n] || dev_w.m_wuser[n] !== host_w.m_wuser[n] ||
          (dev_w.m_wdata[n] & mask) !== (host_w.m_wdata[n] & mask)) begin
        `uvm_error("route", $sformatf({"%0s: W beat %0d is 0x%0h with WSTRB 0x%0h and WUSER ",
                                       "0x%0h on the device port, 0x%0h with 0x%0h and 0x%0h on ",
                                       "the host port"},
                                      name, n, dev_w.m_wdata[n] & mask, dev_w.m_wstrb[n],
                                      dev_w.m_wuser[n], host_w.m_wdata[n] & mask,
                                      host_w.m_wstrb[n], host_w.m_wuser[n]))
      end
    end
    if (host_w.m_bresp !== dev_w.m_bresp || host_w.m_buser !== dev_w.m_buser) begin
      `uvm_error("route", $sformatf({"%0s: BRESP 0x%0h and BUSER 0x%0h on the host port, 0x%0h ",
                                     "and 0x%0h from the device"},
                                    name, host_w.m_bresp, host_w.m_buser, dev_w.m_bresp,
                                    dev_w.m_buser))
    end
  end else if ($cast(host_r, host_obs.item) && $cast(dev_r, dev_obs.item)) begin
    check_field(name, "ARADDR", dev_r.m_araddr, host_r.m_araddr);
    check_field(name, "ARLEN", dev_r.m_arlen, host_r.m_arlen);
    check_field(name, "ARSIZE", dev_r.m_arsize, host_r.m_arsize);
    check_field(name, "ARBURST", dev_r.m_arburst, host_r.m_arburst);
    check_field(name, "ARLOCK", dev_r.m_arlock, host_r.m_arlock);
    check_field(name, "ARCACHE", dev_r.m_arcache, host_r.m_arcache);
    check_field(name, "ARPROT", dev_r.m_arprot, host_r.m_arprot);
    check_field(name, "ARQOS", dev_r.m_arqos, host_r.m_arqos);
    check_field(name, "ARREGION", dev_r.m_arregion, host_r.m_arregion);
    check_field(name, "ARUSER", dev_r.m_aruser, host_r.m_aruser);
    if (host_r.m_rdata.size() != dev_r.m_rdata.size()) begin
      `uvm_error("route", $sformatf("%0s: %0d R beats on the host port, %0d from the device",
                                    name, host_r.m_rdata.size(), dev_r.m_rdata.size()))
    end
    for (int unsigned n = 0; n < host_r.m_rdata.size() && n < dev_r.m_rdata.size(); n++) begin
      bit [AxiMaxDataWidth-1:0] mask = beat_mask(host_r, n);

      if (host_r.m_rresp[n] !== dev_r.m_rresp[n] || host_r.m_ruser[n] !== dev_r.m_ruser[n] ||
          (host_r.m_rdata[n] & mask) !== (dev_r.m_rdata[n] & mask)) begin
        `uvm_error("route", $sformatf({"%0s: R beat %0d is 0x%0h with RRESP 0x%0h and RUSER ",
                                       "0x%0h on the host port, 0x%0h with 0x%0h and 0x%0h ",
                                       "from the device"},
                                      name, n, host_r.m_rdata[n] & mask, host_r.m_rresp[n],
                                      host_r.m_ruser[n], dev_r.m_rdata[n] & mask,
                                      dev_r.m_rresp[n], dev_r.m_ruser[n]))
      end
    end
  end else begin
    `uvm_error("route", $sformatf("%0s: the device port carries %0s", name,
                                  dev_obs.item.convert2string()))
  end
endfunction : check_routed

function void axi_xbar_scoreboard::check_field(string name, string field,
                                               logic [AxiMaxReqUserWidth-1:0] dev,
                                               logic [AxiMaxReqUserWidth-1:0] host);
  if (dev !== host) begin
    `uvm_error("route", $sformatf("%0s: %0s is 0x%0h on the device port, 0x%0h on the host port",
                                  name, field, dev, host))
  end
endfunction : check_field

function bit [AxiMaxDataWidth-1:0] axi_xbar_scoreboard::beat_mask(axi_mon_read_item item,
                                                                  int unsigned n);
  addr_t                    beat_addr;
  int unsigned              lower, upper;
  bit [AxiMaxDataWidth-1:0] mask = '0;

  axi_beat_lanes(item.m_araddr, item.m_arsize, item.m_arlen, item.m_arburst, cfg.m_bus_bytes, n,
                 beat_addr, lower, upper);
  for (int unsigned lane = lower; lane <= upper; lane++) begin
    mask[8 * lane +: 8] = 8'hff;
  end
  return mask;
endfunction : beat_mask
