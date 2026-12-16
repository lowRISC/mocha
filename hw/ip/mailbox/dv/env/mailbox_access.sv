// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// An access takes effect once between its request and response handshakes. The spec gives no
// tighter bound, so overlapping accesses may take effect in either order.
class mailbox_access;
  // Request-order ID, unique until reset
  int unsigned          id;
  mailbox_port_e        port;
  bit                   is_write;
  mailbox_access_kind_e kind = AccessOther;

  // AXI ID of the request, which its response carries back
  axi_id_t axi_id;

  // Null if the request address maps to no register
  uvm_reg rg;

  // AW/AR and B/R handshake times
  realtime req_time;
  realtime rsp_time;

  // Response fields and write or read data, set when the access completes
  bit            done;
  logic [1:0]    resp;
  bit            ok;
  uvm_reg_data_t data;

  // Set on a write with any byte strobe low
  bit partial_strb;

  // Set when the scoreboard has reported the access as outside the V1 model
  bit unmodelled;

  // Set if an access on the other port was in flight between this request and response
  bit overlapped;

  // Kinds of OKAY access on the other port that overlapped this one and answered first
  bit other_ok_kinds[mailbox_access_kind_e];

  // Model values the access saw when it took effect. The scoreboard sets each known bit when every
  // state it keeps agrees on that value.
  mailbox_seen_t seen;
  bit            level_known[NumPorts];
  bit            wirqt_known[NumPorts];
  bit            rirqt_known[NumPorts];

  // Class specific methods
  extern function new(mailbox_port_e port, bit is_write, uvm_reg rg, realtime req_time);
  extern function string convert2string();
endclass : mailbox_access


function mailbox_access::new(mailbox_port_e port, bit is_write, uvm_reg rg, realtime req_time);
  this.port     = port;
  this.is_write = is_write;
  this.rg       = rg;
  this.req_time = req_time;
endfunction : new

function string mailbox_access::convert2string();
  return $sformatf("%0s of %0s on port %0s with ID 0x%0h, request at %0t, response at %0t",
                   is_write ? "write" : "read", (rg == null) ? "no register" : rg.get_name(),
                   PortName[port], axi_id, req_time, rsp_time);
endfunction : convert2string
