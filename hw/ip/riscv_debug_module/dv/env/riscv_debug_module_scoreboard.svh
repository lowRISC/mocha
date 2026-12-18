// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`uvm_analysis_imp_decl(_exp)
`uvm_analysis_imp_decl(_sys_req)
`uvm_analysis_imp_decl(_sys_txn)
`uvm_analysis_imp_decl(_hart_req_count)
`uvm_analysis_imp_decl(_pins_obs)

// Compare what the predictor expects with what the monitors observed:
// - the response and the data of every DTM read, DMI access and debug memory access
// - each system bus access with the next transaction on the host port, which carries nothing
//   else, started no earlier than the DMI request that triggered the access and completed no later
//   than the DMI access that reported it done
// - the status pins, at every change and at the completion of each DMI write of dmcontrol. Between
//   the request and the completion of such a write, and at the reset release, a pin may still show
//   its value from before the change.
// Count the checks of each kind, and report at the end of the test what was left unpaired or
// unanswered and the kinds that saw fewer checks than the test asks for.
class riscv_debug_module_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(riscv_debug_module_scoreboard)

  // Set by the environment before build_phase
  riscv_debug_module_env_cfg cfg;

  uvm_analysis_imp_exp #(riscv_debug_module_exp_item, riscv_debug_module_scoreboard) m_exp_imp;
  uvm_analysis_imp_sys_req #(axi_mon_item, riscv_debug_module_scoreboard)            m_sys_req_imp;
  uvm_analysis_imp_sys_txn #(axi_mon_item, riscv_debug_module_scoreboard)            m_sys_txn_imp;
  uvm_analysis_imp_hart_req_count #(axi_mon_item, riscv_debug_module_scoreboard)     m_hart_req_imp;
  uvm_analysis_imp_pins_obs #(riscv_debug_module_pins_item,
                              riscv_debug_module_scoreboard)                         m_pins_imp;

  // A transaction completed on the host port, with the times of its request and its completion
  typedef struct {
    axi_mon_item item;
    realtime     requested;
    realtime     done;
  } sys_txn_t;

  // System bus accesses waiting for their transaction on the host port, and transactions waiting
  // for their access, oldest first, with the times of the requests the host port accepted
  local riscv_debug_module_exp_item m_sba_q[$];
  local sys_txn_t                   m_sys_txn_q[$];
  local realtime                    m_sys_req_time_q[$];

  // The last expected and observed status pins, and whether the expected ones are settling
  local riscv_debug_module_exp_item  m_exp_pins;
  local riscv_debug_module_pins_item m_obs_pins;
  local bit                          m_settling;

  // The number of checks made, by kind
  local int unsigned m_num_checks[check_kind_e];

  // The number of requests accepted and of transactions completed on each AXI port
  local int unsigned m_num_sys_reqs;
  local int unsigned m_num_sys_txns;
  local int unsigned m_num_hart_reqs;
  local int unsigned m_num_hart_txns;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void check_phase(uvm_phase phase);

  // Class specific methods

  // Take an expectation of the predictor
  extern function void write_exp(riscv_debug_module_exp_item exp);

  // Take a request accepted on the host port
  extern function void write_sys_req(axi_mon_item item);

  // Take a transaction completed on the host port
  extern function void write_sys_txn(axi_mon_item item);

  // Count a request accepted on the device port
  extern function void write_hart_req_count(axi_mon_item item);

  // Take a change of the status pins
  extern function void write_pins_obs(riscv_debug_module_pins_item item);

  // Check a DTM read against its expectation
  extern local function void check_dtm_read(riscv_debug_module_exp_item exp);

  // Check a DMI access against its expectation
  extern local function void check_dmi(riscv_debug_module_exp_item exp);

  // Check a transaction on the device port against its expectation
  extern local function void check_dev_access(riscv_debug_module_exp_item exp);

  // Pair the system bus accesses with the transactions on the host port, oldest first
  extern local function void pair_sba();

  // Check a system bus access against the transaction it gave on the host port
  extern local function void check_sba(riscv_debug_module_exp_item exp, sys_txn_t txn);

  // Check the observed status pins against the expected ones, and count the request edges that
  // the expectation confirms
  extern local function void check_pins(riscv_debug_module_pins_item last);

  // Report a read whose data matches none of its candidates on the checked bits
  //
  //    kind:       The report id
  //    name:       The access, for the report
  //    act:        The data read
  //    candidates: The values it may hold
  //    mask:       The bits to compare
  extern local function void check_data(string kind, string name, bus_data_t act,
                                        ref bus_data_t candidates[$], input bus_data_t mask);

  // Count a check of kind k, when the comparisons are on and the check compared something
  extern local function void count(check_kind_e k, bit effective = 1'b1);
endclass : riscv_debug_module_scoreboard


function riscv_debug_module_scoreboard::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void riscv_debug_module_scoreboard::build_phase(uvm_phase phase);
  m_exp_imp      = new("m_exp_imp", this);
  m_sys_req_imp  = new("m_sys_req_imp", this);
  m_sys_txn_imp  = new("m_sys_txn_imp", this);
  m_hart_req_imp = new("m_hart_req_imp", this);
  m_pins_imp     = new("m_pins_imp", this);
endfunction : build_phase

function void riscv_debug_module_scoreboard::check_phase(uvm_phase phase);
  if (m_sba_q.size() > 0) begin
    `uvm_error("eot", $sformatf("%0d system bus accesses gave no transaction on the host port",
                                m_sba_q.size()))
  end
  if (m_sys_txn_q.size() > 0) begin
    `uvm_error("eot", $sformatf("%0d transactions on the host port match no system bus access",
                                m_sys_txn_q.size()))
  end
  if (m_num_sys_reqs != m_num_sys_txns) begin
    `uvm_error("eot", $sformatf("%0d requests accepted on the host port, %0d completed",
                                m_num_sys_reqs, m_num_sys_txns))
  end
  if (m_num_hart_reqs != m_num_hart_txns) begin
    `uvm_error("eot", $sformatf("%0d requests accepted on the device port, %0d completed",
                                m_num_hart_reqs, m_num_hart_txns))
  end
  if (cfg.is_active) begin
    foreach (cfg.m_min_checks[k]) begin
      if (!m_num_checks.exists(k) || m_num_checks[k] < cfg.m_min_checks[k]) begin
        `uvm_error("eot", $sformatf("%0d checks of kind %0s, the test asks for at least %0d",
                                    m_num_checks.exists(k) ? m_num_checks[k] : 0, k.name(),
                                    cfg.m_min_checks[k]))
      end
    end
  end
  foreach (m_num_checks[k]) begin
    `uvm_info("eot", $sformatf("%0d checks of kind %0s", m_num_checks[k], k.name()), UVM_LOW)
  end
endfunction : check_phase

function void riscv_debug_module_scoreboard::write_exp(riscv_debug_module_exp_item exp);
  `uvm_info("exp", exp.convert2string(), UVM_HIGH)
  case (exp.m_kind)
    ExpDtmRead: begin
      check_dtm_read(exp);
    end
    ExpDmi: begin
      check_dmi(exp);
    end
    ExpDevAccess: begin
      check_dev_access(exp);
    end
    ExpSba: begin
      m_sba_q.push_back(exp);
      pair_sba();
    end
    ExpPins: begin
      m_exp_pins = exp;
      m_settling = exp.m_settling;
      check_pins(m_obs_pins);
    end
    default: begin
      `uvm_fatal("exp", $sformatf("Unknown expectation kind %0s", exp.m_kind.name()))
    end
  endcase
endfunction : write_exp

function void riscv_debug_module_scoreboard::write_sys_req(axi_mon_item item);
  m_num_sys_reqs++;
  m_sys_req_time_q.push_back($realtime);
endfunction : write_sys_req

function void riscv_debug_module_scoreboard::write_sys_txn(axi_mon_item item);
  sys_txn_t txn;

  m_num_sys_txns++;
  txn.item = item;
  txn.done = $realtime;
  // The host port carries one access at a time, so the requests complete in order
  if (m_sys_req_time_q.size() > 0) begin
    txn.requested = m_sys_req_time_q.pop_front();
  end else begin
    `uvm_error("sba", $sformatf("%0s completed on the host port with no request seen",
                                item.convert2string()))
    txn.requested = txn.done;
  end
  m_sys_txn_q.push_back(txn);
  pair_sba();
endfunction : write_sys_txn

function void riscv_debug_module_scoreboard::write_hart_req_count(axi_mon_item item);
  m_num_hart_reqs++;
endfunction : write_hart_req_count

function void riscv_debug_module_scoreboard::write_pins_obs(riscv_debug_module_pins_item item);
  riscv_debug_module_pins_item last = m_obs_pins;

  m_obs_pins = item;
  if (m_exp_pins != null) begin
    check_pins(last);
  end
endfunction : write_pins_obs

function void riscv_debug_module_scoreboard::check_dtm_read(riscv_debug_module_exp_item exp);
  if (cfg.en_scb) begin
    check_data("dtm", exp.m_name, exp.m_dtm.dout, exp.m_candidates, exp.m_mask);
  end
  count(exp.m_check, exp.m_mask != 0);
endfunction : check_dtm_read

function void riscv_debug_module_scoreboard::check_dmi(riscv_debug_module_exp_item exp);
  jtag_dmi_item item = exp.m_dmi;

  if (cfg.en_scb) begin
    if ((item.rsp_op == DmiOpOk) != exp.m_exp_ok) begin
      `uvm_error("dmi", $sformatf("DMI %0s of %0s answered %0s, expected %0s",
                                  exp.m_is_read ? "read" : "write", exp.m_name, item.rsp_op.name(),
                                  exp.m_exp_ok ? "OK" : "an error"))
    end
    if (exp.m_is_read && item.rsp_op == DmiOpOk) begin
      check_data("dmi", exp.m_name, item.rdata, exp.m_candidates, exp.m_mask);
    end
  end
  count(exp.m_check, !exp.m_is_read || exp.m_mask != 0);
endfunction : check_dmi

function void riscv_debug_module_scoreboard::check_dev_access(riscv_debug_module_exp_item exp);
  axi_mon_write_item witem;
  axi_mon_read_item  ritem;

  m_num_hart_txns++;
  if ($cast(witem, exp.m_dev)) begin
    if (cfg.en_scb && (witem.m_bresp inside {RespOkay, RespExOkay}) != exp.m_exp_ok) begin
      `uvm_error("dev", $sformatf("Write of %0s answered BRESP 0x%0h, expected %0s", exp.m_name,
                                  witem.m_bresp, exp.m_exp_ok ? "OKAY" : "an error"))
    end
    count(exp.m_check);
  end else if ($cast(ritem, exp.m_dev)) begin
    bit [AxiMaxAddrWidth-1:0] beat_addr;
    int unsigned              lower, upper;
    bus_data_t                lanes = '0;

    axi_beat_lanes(ritem.m_araddr, ritem.m_arsize, ritem.m_arlen, ritem.m_arburst,
                   cfg.m_bus_bytes, 0, beat_addr, lower, upper);
    for (int unsigned lane = lower; lane <= upper; lane++) begin
      lanes[8 * lane +: 8] = 8'hff;
    end
    if (cfg.en_scb) begin
      if (ritem.m_rdata.size() != 1) begin
        `uvm_error("dev", $sformatf("Read of %0s got %0d beats, expected one", exp.m_name,
                                    ritem.m_rdata.size()))
      end else begin
        if ((ritem.m_rresp[0] inside {RespOkay, RespExOkay}) != exp.m_exp_ok) begin
          `uvm_error("dev", $sformatf("Read of %0s answered RRESP 0x%0h, expected %0s", exp.m_name,
                                      ritem.m_rresp[0], exp.m_exp_ok ? "OKAY" : "an error"))
        end
        if (ritem.m_rresp[0] inside {RespOkay, RespExOkay}) begin
          check_data("dev", exp.m_name, ritem.m_rdata[0], exp.m_candidates, exp.m_mask & lanes);
        end
      end
    end
    count(exp.m_check, (exp.m_mask & lanes) != 0);
  end else begin
    `uvm_fatal("dev", "The device port item is neither a write nor a read")
  end
endfunction : check_dev_access

function void riscv_debug_module_scoreboard::pair_sba();
  while (m_sba_q.size() > 0 && m_sys_txn_q.size() > 0) begin
    riscv_debug_module_exp_item exp = m_sba_q.pop_front();
    sys_txn_t                   txn = m_sys_txn_q.pop_front();

    if (cfg.en_scb) begin
      check_sba(exp, txn);
    end
    count(exp.m_check);
  end
endfunction : pair_sba

function void riscv_debug_module_scoreboard::check_sba(riscv_debug_module_exp_item exp,
                                                       sys_txn_t txn);
  sba_access_item        sba  = exp.m_sba;
  string                 name = exp.convert2string();
  bit [AxiRespWidth-1:0] resp;
  axi_mon_write_item     witem;
  axi_mon_read_item      ritem;
  bus_data_t             candidates[$];

  if (exp.m_is_read != (txn.item.get_dir() == AXI_READ)) begin
    `uvm_error("sba", $sformatf("%0s gave %0s", name, txn.item.convert2string()))
    return;
  end
  if (txn.requested < exp.m_trigger_time || txn.done > exp.m_done_time) begin
    `uvm_error("sba", $sformatf({"%0s gave a transaction requested at %0t and completed at %0t, ",
                                 "outside the DMI request at %0t and the DMI access that ",
                                 "reported it done at %0t"},
                                name, txn.requested, txn.done, exp.m_trigger_time,
                                exp.m_done_time))
  end
  if (txn.item.get_addr() != exp.m_sba_addr) begin
    `uvm_error("sba", $sformatf("%0s gave a transaction at 0x%0h", name, txn.item.get_addr()))
  end
  if ($cast(witem, txn.item)) begin
    bus_data_t lanes = '0;

    foreach (witem.m_wstrb[0][lane]) begin
      if (exp.m_sba_strb[lane]) begin
        lanes[8 * lane +: 8] = 8'hff;
      end
    end
    if (witem.m_wdata.size() != 1 || witem.m_awlen != 0) begin
      `uvm_error("sba", $sformatf("%0s gave %0d write beats, expected one", name,
                                  witem.m_wdata.size()))
      return;
    end
    // The access has the size the debugger asked for (3.9 and 3.12.18)
    if (witem.m_awsize != $clog2(exp.m_sba_bytes)) begin
      `uvm_error("sba", $sformatf("%0s gave AWSIZE %0d, expected %0d", name, witem.m_awsize,
                                  $clog2(exp.m_sba_bytes)))
    end
    // An ordinary write: an exclusive one may leave the data unwritten (3.12.23)
    if (witem.m_awlock !== 1'b0) begin
      `uvm_error("sba", $sformatf("%0s gave an exclusive write", name))
    end
    if (witem.m_wstrb[0] !== exp.m_sba_strb) begin
      `uvm_error("sba", $sformatf("%0s gave WSTRB 0x%0h, expected 0x%0h", name, witem.m_wstrb[0],
                                  exp.m_sba_strb))
    end
    candidates.push_back(exp.m_sba_wdata);
    check_data("sba", name, witem.m_wdata[0], candidates, lanes);
    resp = witem.m_bresp;
  end else if ($cast(ritem, txn.item)) begin
    bit [AxiMaxAddrWidth-1:0] beat_addr;
    int unsigned              lower, upper;
    int unsigned              lane = exp.m_sba_addr % cfg.m_bus_bytes;
    bus_data_t                bytes_mask = (bus_data_t'(1) << (8 * exp.m_sba_bytes)) - 1;

    if (ritem.m_rdata.size() != 1 || ritem.m_arlen != 0) begin
      `uvm_error("sba", $sformatf("%0s gave %0d read beats, expected one", name,
                                  ritem.m_rdata.size()))
      return;
    end
    // The access has the size the debugger asked for (3.9 and 3.12.18): a wider read reaches
    // bytes the debugger did not ask for
    if (ritem.m_arsize != $clog2(exp.m_sba_bytes)) begin
      `uvm_error("sba", $sformatf("%0s gave ARSIZE %0d, expected %0d", name, ritem.m_arsize,
                                  $clog2(exp.m_sba_bytes)))
    end
    // The beat must carry the bytes of the access, and sbdata the bytes read from their lanes
    axi_beat_lanes(ritem.m_araddr, ritem.m_arsize, ritem.m_arlen, ritem.m_arburst,
                   cfg.m_bus_bytes, 0, beat_addr, lower, upper);
    if (lower > lane || upper < lane + exp.m_sba_bytes - 1) begin
      `uvm_error("sba", $sformatf("%0s gave a beat on lanes %0d to %0d", name, lower, upper))
    end
    resp = ritem.m_rresp[0];
    if (resp inside {RespOkay, RespExOkay}) begin
      candidates.push_back(ritem.m_rdata[0] >> (8 * lane));
      check_data("sba", name, sba.rdata[0], candidates, bytes_mask);
    end
  end else begin
    `uvm_fatal("sba", "The host port item is neither a write nor a read")
  end
  // The error the access reports follows the bus response (3.12.18)
  if (resp inside {RespOkay, RespExOkay}) begin
    if (sba.is_err != SbaErrNone) begin
      `uvm_error("sba", $sformatf("%0s reported sberror %0s after an OKAY response", name,
                                  sba.is_err.name()))
    end
  end else if (!(sba.is_err inside {exp.m_sba_bus_errors})) begin
    `uvm_error("sba", $sformatf("%0s reported sberror %0s after response 0x%0h", name,
                                sba.is_err.name(), resp))
  end
  if (sba.is_busy_err || sba.timed_out) begin
    `uvm_error("sba", $sformatf("%0s reported sbbusyerror %0b and timed out %0b", name,
                                sba.is_busy_err, sba.timed_out))
  end
endfunction : check_sba

function void riscv_debug_module_scoreboard::check_pins(riscv_debug_module_pins_item last);
  pins_val_t obs;
  bit        matches_exp;
  bit        matches_prev;

  if (m_obs_pins == null) begin
    return;
  end
  obs          = m_obs_pins.status();
  matches_exp  = (obs === m_exp_pins.m_pins);
  matches_prev = (obs === m_exp_pins.m_pins_prev);
  if (m_settling && matches_exp && !m_obs_pins.m_reset_release) begin
    m_settling = 1'b0;
  end
  if (cfg.en_scb) begin
    if ($isunknown(obs)) begin
      `uvm_error("pins", $sformatf("Observed %0s: a status pin is unknown",
                                   m_obs_pins.convert2string()))
    end else if (m_obs_pins.m_reset_release && !matches_prev) begin
      // The outputs still hold their reset values at the edge where the wrapper captures the enable
      `uvm_error("pins", $sformatf("Observed %0s, expected the reset values %0b %0b %0b",
                                   m_obs_pins.convert2string(), m_exp_pins.m_pins_prev.debug_req,
                                   m_exp_pins.m_pins_prev.ndmreset_req,
                                   m_exp_pins.m_pins_prev.debug_en_o))
    end else if (m_obs_pins.m_after_release && !matches_exp) begin
      // The outputs show the captured enable from the clock after the capture
      `uvm_error("pins", $sformatf("Observed %0s after the reset release, expected %0s",
                                   m_obs_pins.convert2string(), m_exp_pins.convert2string()))
    end else if (!m_obs_pins.m_reset_release && !matches_exp && !(m_settling && matches_prev)) begin
      `uvm_error("pins", $sformatf("Observed %0s, expected %0s", m_obs_pins.convert2string(),
                                   m_exp_pins.convert2string()))
    end
  end
  // The two samples around the reset release are checked once, at their arrival: a later
  // expectation compares them as ordinary samples
  m_obs_pins.m_reset_release = 1'b0;
  m_obs_pins.m_after_release = 1'b0;
  // A request edge the expectation confirms
  if (last != null && matches_exp) begin
    if (obs.debug_req && !last.pin(PinDebugReqO)) begin
      count(ChkDebugReqRise);
    end
    if (obs.ndmreset_req && !last.pin(PinNdmresetReqO)) begin
      count(ChkNdmresetReqRise);
    end
  end
endfunction : check_pins

function void riscv_debug_module_scoreboard::check_data(string kind, string name, bus_data_t act,
                                                        ref bus_data_t candidates[$],
                                                        input bus_data_t mask);
  string exp_str;

  foreach (candidates[i]) begin
    if ((act & mask) === (candidates[i] & mask)) begin
      return;
    end
    exp_str = {exp_str, $sformatf(" 0x%0h", candidates[i] & mask)};
  end
  `uvm_error(kind, $sformatf("Read of %0s returned 0x%0h, expected%0s on the bits 0x%0h", name,
                             act & mask, exp_str, mask))
endfunction : check_data

function void riscv_debug_module_scoreboard::count(check_kind_e k, bit effective = 1'b1);
  if (!cfg.en_scb || !effective) begin
    return;
  end
  if (!m_num_checks.exists(k)) begin
    m_num_checks[k] = 0;
  end
  m_num_checks[k]++;
endfunction : count
