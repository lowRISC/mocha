// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// An interface to track an AXI write request channel

  `include "uvm_macros.svh"

interface axi_write_request_if (input clk_i, input rst_ni);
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

  // The ID_W_WIDTH property. Set this by calling set_id_w_width().
  int unsigned id_w_width = AxiMaxIdWidth;

  // The ADDR_WIDTH property. Set this by calling set_addr_width().
  int unsigned addr_width = AxiMaxAddrWidth;

  // The USER_REQ_WIDTH property. Set this by calling set_user_req_width().
  int unsigned user_req_width = AxiMaxReqUserWidth;

  // The core defined signals for the write request channel.
  //
  // This interface uses a max footprint approach. Signals of configurable width (like awid) might
  // only use the lower bits.
  //
  // Not all possible write request channel signals are included. Not included are:
  //
  //    - AWDOMAIN      (Shareable_Transactions is false)
  //    - AWSNOOP       (AWSNOOP_WIDTH is zero)
  //    - AWSTASHNID    (Cache_Stash_Transactions is false)
  //    - AWSTASHNIDLEN (Cache_Stash_Transactions is false)
  //    - AWSTASHLPID   (Cache_Stash_Transactions is false)
  //    - AWSTASHLPIDEN (Cache_Stash_Transactions is false)
  //    - AWTRACE       (Trace_Signals is false)
  //    - AWLOOP        (Loopback_Signals is false)
  //    - AWMMU*        (Untranslated_Transactions is false)
  //    - AWPBHA        (Untranslated_Transactions is false)
  //    - AWNSAID       (NSAccess_Identifiers is false)
  //    - AWSUBSYSID    (SUBSYSID_WIDTH is zero)
  //    - AWATOP        (Atomic_Transactions is false)
  //    - AWMPAM        (MPAM_Support is false)
  //    - AWIDUNQ       (Unique_ID_Support is false)
  //    - AWCMO         (AWCMO_WIDTH is zero)
  //    - AWTAGOP       (MTE_Support is false)
  wire                            awvalid;
  wire                            awready;
  wire [AxiMaxIdWidth-1:0]        awid;
  wire [AxiMaxAddrWidth-1:0]      awaddr;
  wire [AxiRegionWidth-1:0]       awregion;
  wire [AxiLenWidth-1:0]          awlen;
  wire [AxiSizeWidth-1:0]         awsize;
  wire [AxiBurstWidth-1:0]        awburst;
  wire                            awlock;
  wire [AxiCacheWidth-1:0]        awcache;
  wire [AxiProtWidth-1:0]         awprot;
  wire [AxiQosWidth-1:0]          awqos;
  wire [AxiMaxReqUserWidth-1:0]   awuser;

  // In Manager mode, mgr_cb drives *_driven; *_internal tracks it, masks configurable widths and
  // clears on reset
  logic                           awvalid_driven, awvalid_internal;
  logic [AxiMaxIdWidth-1:0]       awid_driven, awid_internal;
  logic [AxiMaxAddrWidth-1:0]     awaddr_driven, awaddr_internal;
  logic [AxiRegionWidth-1:0]      awregion_driven, awregion_internal;
  logic [AxiLenWidth-1:0]         awlen_driven, awlen_internal;
  logic [AxiSizeWidth-1:0]        awsize_driven, awsize_internal;
  logic [AxiBurstWidth-1:0]       awburst_driven, awburst_internal;
  logic                           awlock_driven, awlock_internal;
  logic [AxiCacheWidth-1:0]       awcache_driven, awcache_internal;
  logic [AxiProtWidth-1:0]        awprot_driven, awprot_internal;
  logic [AxiQosWidth-1:0]         awqos_driven, awqos_internal;
  logic [AxiMaxReqUserWidth-1:0]  awuser_driven, awuser_internal;

  // A copy of awready, which is driven by sub_cb (only used if if_mode == Subordinate). The
  // awready_driven signal is directly driven by the clocking block. The awready_internal signal
  // tracks it, but is also cleared on reset.
  logic                           awready_driven, awready_internal;

  // Masks used when converting some *_driven signals to *_internal
  logic [AxiMaxIdWidth-1:0]       awid_mask;
  logic [AxiMaxAddrWidth-1:0]     awaddr_mask;
  logic [AxiMaxReqUserWidth-1:0]  awuser_mask;

  assign awid_mask   = (AxiMaxIdWidth'(1) << id_w_width) - 1;
  assign awaddr_mask = (AxiMaxAddrWidth'(1) << addr_width) - 1;
  assign awuser_mask = (AxiMaxReqUserWidth'(1) << user_req_width) - 1;

  clocking mon_cb @(posedge clk_i);
    input awvalid;
    input awready;
    input awid;
    input awaddr;
    input awregion;
    input awlen;
    input awsize;
    input awburst;
    input awlock;
    input awcache;
    input awprot;
    input awqos;
    input awuser;
  endclocking

  clocking mgr_cb @(posedge clk_i);
    output awvalid  = awvalid_driven;
    input  awready;
    output awid     = awid_driven;
    output awaddr   = awaddr_driven;
    output awregion = awregion_driven;
    output awlen    = awlen_driven;
    output awsize   = awsize_driven;
    output awburst  = awburst_driven;
    output awlock   = awlock_driven;
    output awcache  = awcache_driven;
    output awprot   = awprot_driven;
    output awqos    = awqos_driven;
    output awuser   = awuser_driven;
  endclocking

  clocking sub_cb @(posedge clk_i);
    input  awvalid;
    output awready = awready_driven;
    input  awid;
    input  awaddr;
    input  awregion;
    input  awlen;
    input  awsize;
    input  awburst;
    input  awlock;
    input  awcache;
    input  awprot;
    input  awqos;
    input  awuser;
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

  // A clocking block drive takes effect at the next clock edge. Clear AWVALID as soon as reset
  // asserts, so that a release at that edge cannot show the old value for a delta cycle.
  always @(negedge rst_ni) begin
    awvalid_driven = 1'b0;
  end

  always_comb begin
    if (!rst_ni) begin
      awvalid_internal  = '0;
      awready_internal  = '0;
      awid_internal     = '0;
      awaddr_internal   = '0;
      awregion_internal = '0;
      awlen_internal    = '0;
      awsize_internal   = '0;
      awburst_internal  = '0;
      awlock_internal   = '0;
      awcache_internal  = '0;
      awprot_internal   = '0;
      awqos_internal    = '0;
      awuser_internal   = '0;
    end else begin
      awvalid_internal  = awvalid_driven;
      awready_internal  = awready_driven;
      awid_internal     = awid_driven & awid_mask;
      awaddr_internal   = awaddr_driven & awaddr_mask;
      awregion_internal = awregion_driven;
      awlen_internal    = awlen_driven;
      awsize_internal   = awsize_driven;
      awburst_internal  = awburst_driven;
      awlock_internal   = awlock_driven;
      awcache_internal  = awcache_driven;
      awprot_internal   = awprot_driven;
      awqos_internal    = awqos_driven;
      awuser_internal   = awuser_driven & awuser_mask;
    end
  end

  assign awvalid  = (if_mode == Manager)     ? awvalid_internal  : 'z;
  assign awready  = (if_mode == Subordinate) ? awready_internal  : 'z;
  assign awid     = (if_mode == Manager)     ? awid_internal     : 'z;
  assign awaddr   = (if_mode == Manager)     ? awaddr_internal   : 'z;
  assign awregion = (if_mode == Manager)     ? awregion_internal : 'z;
  assign awlen    = (if_mode == Manager)     ? awlen_internal    : 'z;
  assign awsize   = (if_mode == Manager)     ? awsize_internal   : 'z;
  assign awburst  = (if_mode == Manager)     ? awburst_internal  : 'z;
  assign awlock   = (if_mode == Manager)     ? awlock_internal   : 'z;
  assign awcache  = (if_mode == Manager)     ? awcache_internal  : 'z;
  assign awprot   = (if_mode == Manager)     ? awprot_internal   : 'z;
  assign awqos    = (if_mode == Manager)     ? awqos_internal    : 'z;
  assign awuser   = (if_mode == Manager)     ? awuser_internal   : 'z;

  // Set the ID_W_WIDTH property. The allowed range is 0..32 (see AMBA AXI protocol specification,
  // issue J, section B1.3)
  function void set_id_w_width(int unsigned width);
    if (width > 32) begin
      `uvm_error($sformatf("%m"),
                 $sformatf("Cannot set ID_W_WIDTH to %0d: maximum in spec is 32.", width))
      width = 32;
    end

    id_w_width = width;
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
