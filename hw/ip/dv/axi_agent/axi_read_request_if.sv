// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// An interface to track an AXI read request channel

  `include "uvm_macros.svh"

interface axi_read_request_if (input clk_i, input rst_ni);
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

  // The ID_R_WIDTH property. Set this by calling set_id_r_width().
  int unsigned id_r_width = AxiMaxIdWidth;

  // The ADDR_WIDTH property. Set this by calling set_addr_width().
  int unsigned addr_width = AxiMaxAddrWidth;

  // The USER_REQ_WIDTH property. Set this by calling set_user_req_width().
  int unsigned user_req_width = AxiMaxReqUserWidth;

  // The core defined signals for the read request channel.
  //
  // This interface uses a max footprint approach. Signals of configurable width (like arid) might
  // only use the lower bits.
  //
  // Not all possible read request channel signals are included. Not included are:
  //
  //    - ARNSE      (RME_Support is false)
  //    - ARDOMAIN   (Shareable_Transactions is false)
  //    - ARSNOOP    (ARSNOOP_WIDTH is zero)
  //    - ARTRACE    (Trace_Signals is false)
  //    - ARMMU*     (Untranslated_Transactions is false)
  //    - ARPBHA     (Untranslated_Transactions is false)
  //    - ARNSAID    (NSAccess_Identifiers is false)
  //    - ARSUBSYSID (SUBSYSID_WIDTH is zero)
  //    - ARMPAM     (MPAM_Support is false)
  //    - ARCHUNKEN  (Read_Data_Chunking is false)
  //    - ARIDUNQ    (Unique_ID_Support is false)
  //    - ARTAGOP    (MTE_Support is false)
  wire                            arvalid;
  wire                            arready;
  wire [AxiMaxIdWidth-1:0]        arid;
  wire [AxiMaxAddrWidth-1:0]      araddr;
  wire [AxiRegionWidth-1:0]       arregion;
  wire [AxiLenWidth-1:0]          arlen;
  wire [AxiSizeWidth-1:0]         arsize;
  wire [AxiBurstWidth-1:0]        arburst;
  wire                            arlock;
  wire [AxiCacheWidth-1:0]        arcache;
  wire [AxiProtWidth-1:0]         arprot;
  wire [AxiQosWidth-1:0]          arqos;
  wire [AxiMaxReqUserWidth-1:0]   aruser;

  // In Manager mode, mgr_cb drives *_driven; *_internal tracks it, masks configurable widths and
  // clears on reset
  logic                           arvalid_driven, arvalid_internal;
  logic [AxiMaxIdWidth-1:0]       arid_driven, arid_internal;
  logic [AxiMaxAddrWidth-1:0]     araddr_driven, araddr_internal;
  logic [AxiRegionWidth-1:0]      arregion_driven, arregion_internal;
  logic [AxiLenWidth-1:0]         arlen_driven, arlen_internal;
  logic [AxiSizeWidth-1:0]        arsize_driven, arsize_internal;
  logic [AxiBurstWidth-1:0]       arburst_driven, arburst_internal;
  logic                           arlock_driven, arlock_internal;
  logic [AxiCacheWidth-1:0]       arcache_driven, arcache_internal;
  logic [AxiProtWidth-1:0]        arprot_driven, arprot_internal;
  logic [AxiQosWidth-1:0]         arqos_driven, arqos_internal;
  logic [AxiMaxReqUserWidth-1:0]  aruser_driven, aruser_internal;

  // A copy of arready, which is driven by sub_cb (only used if if_mode == Subordinate). The
  // arready_driven signal is directly driven by the clocking block. The arready_internal signal
  // tracks it, but is cleared on reset.
  logic                           arready_driven, arready_internal;

  // Masks used when converting some *_driven signals to *_internal
  logic [AxiMaxIdWidth-1:0]       arid_mask;
  logic [AxiMaxAddrWidth-1:0]     araddr_mask;
  logic [AxiMaxReqUserWidth-1:0]  aruser_mask;

  assign arid_mask   = (AxiMaxIdWidth'(1) << id_r_width) - 1;
  assign araddr_mask = (AxiMaxAddrWidth'(1) << addr_width) - 1;
  assign aruser_mask = (AxiMaxReqUserWidth'(1) << user_req_width) - 1;

  clocking mon_cb @(posedge clk_i);
    input arvalid;
    input arready;
    input arid;
    input araddr;
    input arregion;
    input arlen;
    input arsize;
    input arburst;
    input arlock;
    input arcache;
    input arprot;
    input arqos;
    input aruser;
  endclocking

  clocking mgr_cb @(posedge clk_i);
    output arvalid  = arvalid_driven;
    input  arready;
    output arid     = arid_driven;
    output araddr   = araddr_driven;
    output arregion = arregion_driven;
    output arlen    = arlen_driven;
    output arsize   = arsize_driven;
    output arburst  = arburst_driven;
    output arlock   = arlock_driven;
    output arcache  = arcache_driven;
    output arprot   = arprot_driven;
    output arqos    = arqos_driven;
    output aruser   = aruser_driven;
  endclocking

  clocking sub_cb @(posedge clk_i);
    input  arvalid;
    output arready = arready_driven;
    input  arid;
    input  araddr;
    input  arregion;
    input  arlen;
    input  arsize;
    input  arburst;
    input  arlock;
    input  arcache;
    input  arprot;
    input  arqos;
    input  aruser;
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

  // A clocking block drive takes effect at the next clock edge. Clear ARVALID as soon as reset
  // asserts, so that a release at that edge cannot show the old value for a delta cycle.
  always @(negedge rst_ni) begin
    arvalid_driven = 1'b0;
  end

  always_comb begin
    if (!rst_ni) begin
      arvalid_internal  = '0;
      arready_internal  = '0;
      arid_internal     = '0;
      araddr_internal   = '0;
      arregion_internal = '0;
      arlen_internal    = '0;
      arsize_internal   = '0;
      arburst_internal  = '0;
      arlock_internal   = '0;
      arcache_internal  = '0;
      arprot_internal   = '0;
      arqos_internal    = '0;
      aruser_internal   = '0;
    end else begin
      arvalid_internal  = arvalid_driven;
      arready_internal  = arready_driven;
      arid_internal     = arid_driven & arid_mask;
      araddr_internal   = araddr_driven & araddr_mask;
      arregion_internal = arregion_driven;
      arlen_internal    = arlen_driven;
      arsize_internal   = arsize_driven;
      arburst_internal  = arburst_driven;
      arlock_internal   = arlock_driven;
      arcache_internal  = arcache_driven;
      arprot_internal   = arprot_driven;
      arqos_internal    = arqos_driven;
      aruser_internal   = aruser_driven & aruser_mask;
    end
  end

  assign arvalid  = (if_mode == Manager)     ? arvalid_internal  : 'z;
  assign arready  = (if_mode == Subordinate) ? arready_internal  : 'z;
  assign arid     = (if_mode == Manager)     ? arid_internal     : 'z;
  assign araddr   = (if_mode == Manager)     ? araddr_internal   : 'z;
  assign arregion = (if_mode == Manager)     ? arregion_internal : 'z;
  assign arlen    = (if_mode == Manager)     ? arlen_internal    : 'z;
  assign arsize   = (if_mode == Manager)     ? arsize_internal   : 'z;
  assign arburst  = (if_mode == Manager)     ? arburst_internal  : 'z;
  assign arlock   = (if_mode == Manager)     ? arlock_internal   : 'z;
  assign arcache  = (if_mode == Manager)     ? arcache_internal  : 'z;
  assign arprot   = (if_mode == Manager)     ? arprot_internal   : 'z;
  assign arqos    = (if_mode == Manager)     ? arqos_internal    : 'z;
  assign aruser   = (if_mode == Manager)     ? aruser_internal   : 'z;

  // Set the ID_R_WIDTH property. The allowed range is 0..32 (see AMBA AXI protocol specification,
  // issue J, section B1.3)
  function void set_id_r_width(int unsigned width);
    if (width > 32) begin
      `uvm_error($sformatf("%m"),
                 $sformatf("Cannot set ID_R_WIDTH to %0d: maximum in spec is 32.", width))
      width = 32;
    end

    id_r_width = width;
  endfunction

  // Set the ADDR_WIDTH property. The allowed range is 1..64 (see AMBA AXI protocol specification,
  // issue J, section B1.3)
  function void set_addr_width(int unsigned width);
    if (width < 1 || width > 64) begin
      `uvm_error($sformatf("%m"),
                 $sformatf("Cannot set ADDR_WIDTH to %0d: range in spec is 1..64.", width))
      width = 64;
    end

    addr_width = width;
  endfunction

  // Set the USER_REQ_WIDTH property. The allowed range is 0..128 (see AMBA AXI protocol
  // specification, issue J, section B1.3)
  function void set_user_req_width(int unsigned width);
    if (width > 128) begin
      `uvm_error($sformatf("%m"),
                 $sformatf("Cannot set USER_REQ_WIDTH to %0d: maximum in spec is 128.", width))
      width = 128;
    end

    user_req_width = width;
  endfunction
endinterface
