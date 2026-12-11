// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The bytes of the transfers in flight, shared by every sequence of a run. Each transfer reserves
// the bytes of its burst before it starts and gives them back when it completes, so that no read
// runs while a write to the same bytes is in flight. H.c does not order the two (A6.1), so the read
// data would not be predictable.

class axi_agent_busy_bytes extends uvm_object;
  `uvm_object_utils(axi_agent_busy_bytes)

  typedef bit [AxiMaxAddrWidth-1:0] addr_t;

  // The byte ranges [lo, hi] of the transfers in flight
  local addr_t m_lo[$];
  local addr_t m_hi[$];

  // The number of ranges given back so far, which a waiting reserve() watches
  local int unsigned m_num_unreserved;

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Class specific methods

  // Wait until no transfer in flight touches the bytes of req, then mark them busy
  extern task reserve(axi_txn_request_item req);

  // Give back the bytes that reserve() marked busy for req
  extern function void unreserve(axi_txn_request_item req);

  // Return the byte range [lo, hi] of req's burst, which is its transaction container, starting at
  // the address for unaligned INCR (AMBA AXI H.c A3.4.1)
  extern local function void get_range(input  axi_txn_request_item req,
                                       output addr_t               lo,
                                       output addr_t               hi);
endclass : axi_agent_busy_bytes


function axi_agent_busy_bytes::new(string name = "");
  super.new(name);
endfunction : new

task axi_agent_busy_bytes::reserve(axi_txn_request_item req);
  addr_t lo, hi;

  get_range(req, lo, hi);
  forever begin
    int unsigned num_unreserved = m_num_unreserved;
    bit          busy = 1'b0;

    foreach (m_lo[i]) begin
      if (lo <= m_hi[i] && m_lo[i] <= hi) begin
        busy = 1'b1;
        break;
      end
    end
    if (!busy) begin
      break;
    end
    wait (m_num_unreserved != num_unreserved);
  end
  m_lo.push_back(lo);
  m_hi.push_back(hi);
endtask : reserve

function void axi_agent_busy_bytes::unreserve(axi_txn_request_item req);
  addr_t lo, hi;

  get_range(req, lo, hi);
  foreach (m_lo[i]) begin
    if (m_lo[i] == lo && m_hi[i] == hi) begin
      m_lo.delete(i);
      m_hi.delete(i);
      m_num_unreserved++;
      return;
    end
  end
endfunction : unreserve

function void axi_agent_busy_bytes::get_range(input  axi_txn_request_item req,
                                              output addr_t               lo,
                                              output addr_t               hi);
  int unsigned nbytes = 1 << req.m_size;
  int unsigned total = nbytes * (req.m_len + 1);

  case (req.m_burst)
    BurstFixed: begin
      lo = req.m_addr;
      hi = (req.m_addr / nbytes) * nbytes + nbytes - 1;
    end
    BurstWrap: begin
      lo = (req.m_addr / total) * total;
      hi = lo + total - 1;
    end
    default: begin
      lo = req.m_addr;
      hi = (req.m_addr / nbytes) * nbytes + total - 1;
    end
  endcase
endfunction : get_range
