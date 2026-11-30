// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// An interface to track an AXI write data channel

  `include "uvm_macros.svh"

interface axi_write_data_if (input clk_i, input rst_ni);
  import axi_widths_pkg::*;
  import axi_agent_pkg::axi_if_mode_e;
  import axi_agent_pkg::Manager;
  import axi_agent_pkg::Subordinate;
  import axi_agent_pkg::Monitor;
  import uvm_pkg::*;

  // The interface mode.
  //
  // Manager drives through mgr_cb; Subordinate drives through sub_cb; Monitor is passive.
  axi_if_mode_e if_mode = Monitor;

  // The DATA_WIDTH property. Set this by calling set_data_width().
  int unsigned data_width = AxiMaxDataWidth;

  // The USER_DATA_WIDTH property. Set this by calling set_user_data_width().
  int unsigned user_data_width = AxiMaxDataUserWidth;

  // The core defined signals for the write request channel.
  //
  // This interface uses a max footprint approach. Signals of configurable width (like wdata) might
  // only use the lower bits.
  //
  // Not all possible write data channel signals are included. Not included are:
  //
  //    - WPOISON  (Poison is false)
  //    - WTRACE   (Trace_Signals is false)
  //    - WTAG*    (MTE_Support is false)
  wire                            wvalid;
  wire                            wready;
  wire [AxiMaxDataWidth-1:0]      wdata;
  wire [AxiMaxStrbWidth-1:0]      wstrb;
  wire                            wlast;
  wire [AxiMaxDataUserWidth-1:0]  wuser;

  // In Manager mode, mgr_cb drives *_driven; *_internal tracks it, masks configurable widths and
  // clears on reset
  logic                           wvalid_driven, wvalid_internal;
  logic [AxiMaxDataWidth-1:0]     wdata_driven, wdata_internal;
  logic [AxiMaxStrbWidth-1:0]     wstrb_driven, wstrb_internal;
  logic                           wlast_driven, wlast_internal;
  logic [AxiMaxDataUserWidth-1:0] wuser_driven, wuser_internal;

  // A copy of wready, which is driven by sub_cb (only used if if_mode == Subordinate). The
  // wready_driven signal is directly driven by the clocking block. The wready_internal signal
  // tracks it, but is also cleared on reset.
  logic                           wready_driven, wready_internal;

  // Masks used when converting some *_driven signals to *_internal
  logic [AxiMaxDataWidth-1:0]     wdata_mask;
  logic [AxiMaxStrbWidth-1:0]     wstrb_mask;
  logic [AxiMaxDataUserWidth-1:0] wuser_mask;

  assign wdata_mask = (AxiMaxDataWidth'(1) << data_width) - 1;
  assign wstrb_mask = (AxiMaxStrbWidth'(1) << ((data_width + 7) / 8)) - 1;
  assign wuser_mask = (AxiMaxDataUserWidth'(1) << user_data_width) - 1;

  clocking mon_cb @(posedge clk_i);
    input wvalid;
    input wready;
    input wdata;
    input wstrb;
    input wlast;
    input wuser;
  endclocking

  clocking mgr_cb @(posedge clk_i);
    output wvalid = wvalid_driven;
    input  wready;
    output wdata  = wdata_driven;
    output wstrb  = wstrb_driven;
    output wlast  = wlast_driven;
    output wuser  = wuser_driven;
  endclocking

  clocking sub_cb @(posedge clk_i);
    input  wvalid;
    output wready = wready_driven;
    input  wdata;
    input  wstrb;
    input  wlast;
    input  wuser;
  endclocking

  // High once a rising edge has sampled rst_ni high (H.c A3.1.2). $sampled reads rst_ni from before
  // the edge, so an edge in the time step of the release does not count.
  bit release_sampled;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      release_sampled <= 1'b0;
    end else begin
      release_sampled <= $sampled(rst_ni);
    end
  end

  // A clocking block drive takes effect at the next clock edge. Clear WVALID as soon as reset
  // asserts, so that a release at that edge cannot show the old value for a delta cycle.
  always @(negedge rst_ni) begin
    wvalid_driven = 1'b0;
  end

  always_comb begin
    if (!rst_ni) begin
      wvalid_internal = '0;
      wready_internal = '0;
      wdata_internal  = '0;
      wstrb_internal  = '0;
      wlast_internal  = '0;
      wuser_internal  = '0;
    end else begin
      wvalid_internal = wvalid_driven;
      wready_internal = wready_driven;
      wdata_internal  = wdata_driven & wdata_mask;
      wstrb_internal  = wstrb_driven & wstrb_mask;
      wlast_internal  = wlast_driven;
      wuser_internal  = wuser_driven & wuser_mask;
    end
  end

  assign wvalid = (if_mode == Manager)     ? wvalid_internal : 'z;
  assign wready = (if_mode == Subordinate) ? wready_internal : 'z;
  assign wdata  = (if_mode == Manager)     ? wdata_internal  : 'z;
  assign wstrb  = (if_mode == Manager)     ? wstrb_internal  : 'z;
  assign wlast  = (if_mode == Manager)     ? wlast_internal  : 'z;
  assign wuser  = (if_mode == Manager)     ? wuser_internal  : 'z;

  // Set the DATA_WIDTH property. The allowed values are 8, 16, 32, 64, 128, 256, 512, 1024 (see
  // AMBA AXI protocol specification, issue J, section B1.3)
  function void set_data_width(int unsigned width);
    if (! (width inside {8, 16, 32, 64, 128, 256, 512, 1024})) begin
      `uvm_error($sformatf("%m"),
                 $sformatf("Cannot set DATA_WIDTH to %0d: must be a value 2^k between 8 and 1024.",
                           width))
      width = 1024;
    end
    if (width < user_data_width * 2) begin
      `uvm_error($sformatf("%m"),
                 $sformatf({"Cannot set DATA_WIDTH to %0d when USER_DATA_WIDTH is %0d: ",
                            "DATA_WIDTH must be at least 2*USER_DATA_WIDTH."},
                            width, user_data_width))
      width = 1024;
    end

    data_width = width;
  endfunction

  // Set the USER_DATA_WIDTH property. The allowed range depends on DATA_WIDTH and is
  // 0..DATA_WIDTH/2 (see AMBA AXI protocol specification, issue J, section B1.3)
  function void set_user_data_width(int unsigned width);
    if (width > data_width / 2) begin
      `uvm_error($sformatf("%m"),
                 $sformatf({"Cannot set USER_DATA_WIDTH to %0d when DATA_WIDTH is %0d: ",
                            "USER_DATA_WIDTH must be in the range 0..DATA_WIDTH/2."},
                            width, data_width))
      width = data_width / 2;
    end

    user_data_width = width;
  endfunction

endinterface
