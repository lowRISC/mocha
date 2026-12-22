// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Count bus activity for self-test completion checks. tb.sv binds one probe to every axi_if.

interface axi_agent_probe_if
  import axi_widths_pkg::*;
(
  input logic                       clk_i,
  input logic                       rst_ni,

  input logic                       awvalid,
  input logic                       awready,
  input logic [AxiMaxAddrWidth-1:0] awaddr,
  input logic [AxiLenWidth-1:0]     awlen,
  input logic [AxiSizeWidth-1:0]    awsize,
  input logic [AxiBurstWidth-1:0]   awburst,
  input logic                       awlock,

  input logic                       wvalid,
  input logic                       wready,
  input logic                       wlast,

  input logic                       bvalid,
  input logic                       bready,
  input logic [AxiRespWidth-1:0]    bresp,

  input logic                       arvalid,
  input logic                       arready,
  input logic [AxiMaxAddrWidth-1:0] araddr,
  input logic [AxiLenWidth-1:0]     arlen,
  input logic [AxiSizeWidth-1:0]    arsize,
  input logic [AxiBurstWidth-1:0]   arburst,
  input logic                       arlock,

  input logic                       rvalid,
  input logic                       rready,
  input logic [AxiRespWidth-1:0]    rresp,

  input int unsigned                addr_width,
  input int unsigned                data_width,
  input bit                         is_lite
);

  // AW and AR burst types and shapes. A boundary burst is INCR with its last byte at a 4KB page
  // end.
  int unsigned m_fixed_bursts, m_incr_bursts, m_wrap_bursts;
  int unsigned m_narrow_bursts, m_unaligned_bursts, m_bursts_to_4kb_boundary;
  int unsigned m_exclusive_requests;

  // B responses and R beats with SLVERR, DECERR and EXOKAY
  int unsigned m_slverr_responses, m_decerr_responses, m_exokay_responses;

  // Since the last reset: AW handshakes, W bursts ended by WLAST (by every W beat in AXI4-Lite),
  // and the W beats of a burst not yet ended
  int unsigned m_aws_since_reset, m_w_bursts_since_reset, m_w_beats_open;

  // Hierarchical name for messages
  string m_path;

  function automatic void count_request(logic [AxiMaxAddrWidth-1:0] addr,
                                        logic [AxiLenWidth-1:0]     len,
                                        logic [AxiSizeWidth-1:0]    size,
                                        logic [AxiBurstWidth-1:0]   burst,
                                        logic                       lock);
    int unsigned nbytes = 1 << size;

    m_fixed_bursts       += (burst == 2'b00);
    m_incr_bursts        += (burst == 2'b01);
    m_wrap_bursts        += (burst == 2'b10);
    m_narrow_bursts      += (nbytes < data_width / 8);
    m_unaligned_bursts   += (addr % nbytes != 0);
    m_exclusive_requests += lock;
    if (burst == 2'b01 && ((((addr >> size) + len + 1) << size) % 4096) == 0) begin
      m_bursts_to_4kb_boundary++;
    end
  endfunction : count_request

  function automatic void count_response(logic [AxiRespWidth-1:0] resp);
    m_slverr_responses += (resp[1:0] == 2'b10);
    m_decerr_responses += (resp[1:0] == 2'b11);
    m_exokay_responses += (resp[1:0] == 2'b01);
  endfunction : count_response

  initial begin
    m_path = $sformatf("%m");
  end

  always @(negedge rst_ni) begin
    m_aws_since_reset      = 0;
    m_w_bursts_since_reset = 0;
    m_w_beats_open         = 0;
  end

  always @(posedge clk_i) begin
    if (rst_ni === 1'b1) begin
      bit aw_hs, w_hs, b_hs, ar_hs, r_hs;

      aw_hs = (awvalid === 1'b1 && awready === 1'b1);
      w_hs  = (wvalid === 1'b1 && wready === 1'b1);
      b_hs  = (bvalid === 1'b1 && bready === 1'b1);
      ar_hs = (arvalid === 1'b1 && arready === 1'b1);
      r_hs  = (rvalid === 1'b1 && rready === 1'b1);

      if (b_hs) begin
        count_response(bresp);
      end
      if (r_hs) begin
        count_response(rresp);
      end
      if (aw_hs) begin
        count_request(awaddr & ((AxiMaxAddrWidth'(1) << addr_width) - 1), awlen, awsize, awburst,
                      awlock);
      end
      if (ar_hs) begin
        count_request(araddr & ((AxiMaxAddrWidth'(1) << addr_width) - 1), arlen, arsize, arburst,
                      arlock);
      end
      m_aws_since_reset += aw_hs;
      if (w_hs) begin
        if (is_lite || wlast === 1'b1) begin
          m_w_bursts_since_reset++;
          m_w_beats_open = 0;
        end else begin
          m_w_beats_open++;
        end
      end
    end
  end

endinterface : axi_agent_probe_if
