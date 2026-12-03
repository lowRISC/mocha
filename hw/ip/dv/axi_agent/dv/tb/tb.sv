// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// AXI agent self-test links, each with at least one agent endpoint. +axi_link selects the link
// under test and enables only its clock (see axi_agent_link_cfg).
//
//   agent            manager agent to subordinate agent, widths from +axi_data_width,
//                    +axi_id_width, +axi_addr_width, +axi_user_width and +axi_lite

module tb;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import axi_widths_pkg::*;
  import axi_agent_pkg::*;
  import axi_agent_env_pkg::*;
  import axi_agent_test_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  // Probe every axi_if to check required bus activity
  bind axi_if axi_agent_probe_if u_probe (
    .clk_i     (clk_i             ),
    .rst_ni    (rst_ni            ),
    .awvalid   (aw_if.awvalid     ),
    .awready   (aw_if.awready     ),
    .awid      (aw_if.awid        ),
    .awaddr    (aw_if.awaddr      ),
    .awlen     (aw_if.awlen       ),
    .awsize    (aw_if.awsize      ),
    .awburst   (aw_if.awburst     ),
    .awlock    (aw_if.awlock      ),
    .wvalid    (w_if.wvalid       ),
    .wready    (w_if.wready       ),
    .wlast     (w_if.wlast        ),
    .bvalid    (b_if.bvalid       ),
    .bready    (b_if.bready       ),
    .bid       (b_if.bid          ),
    .bresp     (b_if.bresp        ),
    .arvalid   (ar_if.arvalid     ),
    .arready   (ar_if.arready     ),
    .arid      (ar_if.arid        ),
    .araddr    (ar_if.araddr      ),
    .arlen     (ar_if.arlen       ),
    .arsize    (ar_if.arsize      ),
    .arburst   (ar_if.arburst     ),
    .arlock    (ar_if.arlock      ),
    .rvalid    (r_if.rvalid       ),
    .rready    (r_if.rready       ),
    .rid       (r_if.rid          ),
    .rresp     (r_if.rresp        ),
    .rlast     (r_if.rlast        ),
    .id_w_width(aw_if.id_w_width  ),
    .id_r_width(ar_if.id_r_width  ),
    .addr_width(aw_if.addr_width  ),
    .data_width(w_if.data_width   ),
    .is_lite   (is_lite           )
  );

  wire agent_clk, agent_rst_n;
  clk_rst_if agent_clk_rst_if (.clk(agent_clk), .rst_n(agent_rst_n));

  // Cross-wire two interfaces so each agent owns its driven side, because if_mode permits only one
  // active role per instance. Leave the undriven side at 'z.
  axi_if u_agent_mgr_if (.clk_i(agent_clk), .rst_ni(agent_rst_n));
  axi_if u_agent_sub_if (.clk_i(agent_clk), .rst_ni(agent_rst_n));

  // With +axi_undriven_footprint, connect only the ID, address, WSTRB and USER bits that the
  // configured bus has. The other bits of each maximum-width signal are undriven at the far end, or
  // driven high with +axi_footprint_ones.
  int unsigned conn_id_bits    = AxiMaxIdWidth;
  int unsigned conn_addr_bits  = AxiMaxAddrWidth;
  int unsigned conn_strb_bits  = AxiMaxStrbWidth;
  int unsigned conn_user_bits  = AxiMaxDataWidth;
  int unsigned conn_ruser_bits = AxiMaxDataWidth;
  logic        conn_fill       = 1'bz;

  // With +axi_x_unstrobed_wdata, the subordinate agent sees X on every WDATA lane whose strobe is
  // low, which a manager may drive with any value (H.c A3.4.4)
  bit x_unstrobed_wdata;

  // Return the low bits of a signal width bits wide, and fill above them
  function automatic logic [AxiMaxDataWidth-1:0] low_bits_only(logic [AxiMaxDataWidth-1:0] value,
                                                              int unsigned             bits,
                                                              int unsigned             width,
                                                              logic                    fill);
    logic [AxiMaxDataWidth-1:0] result = {AxiMaxDataWidth{fill}};

    for (int unsigned i = 0; i < bits && i < width; i++) begin
      result[i] = value[i];
    end
    return result;
  endfunction : low_bits_only

  // Return data with X on every lane whose strobe is not 1
  function automatic logic [AxiMaxDataWidth-1:0] x_unstrobed(logic [AxiMaxDataWidth-1:0] data,
                                                            logic [AxiMaxStrbWidth-1:0] strb);
    logic [AxiMaxDataWidth-1:0] result = data;

    for (int unsigned lane = 0; lane < AxiMaxStrbWidth; lane++) begin
      if (strb[lane] !== 1'b1) begin
        result[8 * lane +: 8] = 'x;
      end
    end
    return result;
  endfunction : x_unstrobed

  assign u_agent_sub_if.aw_if.awvalid  = u_agent_mgr_if.aw_if.awvalid;
  assign u_agent_sub_if.aw_if.awid     = low_bits_only(u_agent_mgr_if.aw_if.awid, conn_id_bits,
                                                       AxiMaxIdWidth, conn_fill);
  assign u_agent_sub_if.aw_if.awaddr   = low_bits_only(u_agent_mgr_if.aw_if.awaddr, conn_addr_bits,
                                                       AxiMaxAddrWidth, conn_fill);
  assign u_agent_sub_if.aw_if.awregion = u_agent_mgr_if.aw_if.awregion;
  assign u_agent_sub_if.aw_if.awlen    = u_agent_mgr_if.aw_if.awlen;
  assign u_agent_sub_if.aw_if.awsize   = u_agent_mgr_if.aw_if.awsize;
  assign u_agent_sub_if.aw_if.awburst  = u_agent_mgr_if.aw_if.awburst;
  assign u_agent_sub_if.aw_if.awlock   = u_agent_mgr_if.aw_if.awlock;
  assign u_agent_sub_if.aw_if.awcache  = u_agent_mgr_if.aw_if.awcache;
  assign u_agent_sub_if.aw_if.awprot   = u_agent_mgr_if.aw_if.awprot;
  assign u_agent_sub_if.aw_if.awqos    = u_agent_mgr_if.aw_if.awqos;
  assign u_agent_sub_if.aw_if.awuser   = low_bits_only(u_agent_mgr_if.aw_if.awuser, conn_user_bits,
                                                       AxiMaxReqUserWidth, conn_fill);
  assign u_agent_mgr_if.aw_if.awready  = u_agent_sub_if.aw_if.awready;

  assign u_agent_sub_if.w_if.wvalid    = u_agent_mgr_if.w_if.wvalid;
  assign u_agent_sub_if.w_if.wdata     = x_unstrobed_wdata ?
                                         x_unstrobed(u_agent_mgr_if.w_if.wdata,
                                                     u_agent_mgr_if.w_if.wstrb) :
                                         u_agent_mgr_if.w_if.wdata;
  assign u_agent_sub_if.w_if.wstrb     = low_bits_only(u_agent_mgr_if.w_if.wstrb, conn_strb_bits,
                                                       AxiMaxStrbWidth, conn_fill);
  assign u_agent_sub_if.w_if.wlast     = u_agent_mgr_if.w_if.wlast;
  assign u_agent_sub_if.w_if.wuser     = low_bits_only(u_agent_mgr_if.w_if.wuser, conn_user_bits,
                                                       AxiMaxDataUserWidth, conn_fill);
  assign u_agent_mgr_if.w_if.wready    = u_agent_sub_if.w_if.wready;

  assign u_agent_mgr_if.b_if.bvalid    = u_agent_sub_if.b_if.bvalid;
  assign u_agent_mgr_if.b_if.bid       = low_bits_only(u_agent_sub_if.b_if.bid, conn_id_bits,
                                                       AxiMaxIdWidth, conn_fill);
  assign u_agent_mgr_if.b_if.bresp     = u_agent_sub_if.b_if.bresp;
  assign u_agent_mgr_if.b_if.buser     = low_bits_only(u_agent_sub_if.b_if.buser, conn_user_bits,
                                                       AxiMaxRespUserWidth, conn_fill);
  assign u_agent_sub_if.b_if.bready    = u_agent_mgr_if.b_if.bready;

  assign u_agent_sub_if.ar_if.arvalid  = u_agent_mgr_if.ar_if.arvalid;
  assign u_agent_sub_if.ar_if.arid     = low_bits_only(u_agent_mgr_if.ar_if.arid, conn_id_bits,
                                                       AxiMaxIdWidth, conn_fill);
  assign u_agent_sub_if.ar_if.araddr   = low_bits_only(u_agent_mgr_if.ar_if.araddr, conn_addr_bits,
                                                       AxiMaxAddrWidth, conn_fill);
  assign u_agent_sub_if.ar_if.arregion = u_agent_mgr_if.ar_if.arregion;
  assign u_agent_sub_if.ar_if.arlen    = u_agent_mgr_if.ar_if.arlen;
  assign u_agent_sub_if.ar_if.arsize   = u_agent_mgr_if.ar_if.arsize;
  assign u_agent_sub_if.ar_if.arburst  = u_agent_mgr_if.ar_if.arburst;
  assign u_agent_sub_if.ar_if.arlock   = u_agent_mgr_if.ar_if.arlock;
  assign u_agent_sub_if.ar_if.arcache  = u_agent_mgr_if.ar_if.arcache;
  assign u_agent_sub_if.ar_if.arprot   = u_agent_mgr_if.ar_if.arprot;
  assign u_agent_sub_if.ar_if.arqos    = u_agent_mgr_if.ar_if.arqos;
  assign u_agent_sub_if.ar_if.aruser   = low_bits_only(u_agent_mgr_if.ar_if.aruser, conn_user_bits,
                                                       AxiMaxReqUserWidth, conn_fill);
  assign u_agent_mgr_if.ar_if.arready  = u_agent_sub_if.ar_if.arready;

  assign u_agent_mgr_if.r_if.rvalid    = u_agent_sub_if.r_if.rvalid;
  assign u_agent_mgr_if.r_if.rid       = low_bits_only(u_agent_sub_if.r_if.rid, conn_id_bits,
                                                       AxiMaxIdWidth, conn_fill);
  assign u_agent_mgr_if.r_if.rdata     = u_agent_sub_if.r_if.rdata;
  assign u_agent_mgr_if.r_if.rresp     = u_agent_sub_if.r_if.rresp;
  assign u_agent_mgr_if.r_if.rlast     = u_agent_sub_if.r_if.rlast;
  assign u_agent_mgr_if.r_if.ruser     = low_bits_only(u_agent_sub_if.r_if.ruser, conn_ruser_bits,
                                                       AxiMaxRUserWidth, conn_fill);
  assign u_agent_sub_if.r_if.rready    = u_agent_mgr_if.r_if.rready;

  initial begin
    string                     link;
    int unsigned               data_width;
    int unsigned               id_width;
    int unsigned               addr_width;
    int unsigned               user_width;
    bit                        is_lite;
    virtual clk_rst_if         clk_rst_vif;
    axi_vif_t                  mgr_vif;
    axi_vif_t                  sub_vif;
    virtual axi_agent_probe_if probe_vif;
    virtual axi_agent_probe_if bus_probes[$];

    // Configure agent-link widths at run time to share one build
    link       = "agent";
    data_width = 64;
    id_width   = 5;
    addr_width = 32;
    user_width = 2;
    is_lite    = 1'b0;
    void'($value$plusargs("axi_link=%s", link));
    void'($value$plusargs("axi_data_width=%0d", data_width));
    void'($value$plusargs("axi_id_width=%0d", id_width));
    void'($value$plusargs("axi_addr_width=%0d", addr_width));
    void'($value$plusargs("axi_user_width=%0d", user_width));
    void'($value$plusargs("axi_lite=%0b", is_lite));

    // Match both instances' bus properties so width masks agree
    u_agent_mgr_if.set_if_mode(Manager);
    u_agent_sub_if.set_if_mode(Subordinate);
    u_agent_mgr_if.set_user_width(user_width);
    u_agent_mgr_if.set_id_width(id_width);
    u_agent_mgr_if.set_addr_width(addr_width);
    u_agent_mgr_if.set_data_width(data_width);
    u_agent_mgr_if.set_lite(is_lite);
    u_agent_sub_if.set_user_width(user_width);
    u_agent_sub_if.set_id_width(id_width);
    u_agent_sub_if.set_addr_width(addr_width);
    u_agent_sub_if.set_data_width(data_width);
    u_agent_sub_if.set_lite(is_lite);
    if ($test$plusargs("axi_undriven_footprint")) begin
      conn_id_bits    = is_lite ? 0 : id_width;
      conn_addr_bits  = addr_width;
      conn_strb_bits  = data_width / 8;
      conn_user_bits  = user_width;
      conn_ruser_bits = 2 * user_width;
      if ($test$plusargs("axi_footprint_ones")) begin
        conn_fill = 1'b1;
      end
    end
    x_unstrobed_wdata = $test$plusargs("axi_x_unstrobed_wdata");

    case (link)
      "agent": begin
        clk_rst_vif = agent_clk_rst_if;
        mgr_vif     = u_agent_mgr_if;
        sub_vif     = u_agent_sub_if;
        probe_vif   = u_agent_mgr_if.u_probe;
        bus_probes  = '{u_agent_mgr_if.u_probe, u_agent_sub_if.u_probe};
      end
      default: begin
        `uvm_fatal("tb", $sformatf("There is no link called %0s.", link))
      end
    endcase

    clk_rst_vif.set_active();
    uvm_config_db#(virtual clk_rst_if)::set(null, "*.env*", "clk_rst_vif", clk_rst_vif);
    uvm_config_db#(axi_vif_t)::set(null, "*.env", "mgr_vif_0", mgr_vif);
    uvm_config_db#(axi_vif_t)::set(null, "*.env", "sub_vif_0", sub_vif);
    uvm_config_db#(virtual axi_agent_probe_if)::set(null, "*.env", "probe_vif", probe_vif);

    // Publish a probe for every bus of the link, for the checks at the end of the test
    foreach (bus_probes[i]) begin
      uvm_config_db#(virtual axi_agent_probe_if)::set(null, "*.env",
                                                      $sformatf("bus_probe_vif_%0d", i),
                                                      bus_probes[i]);
    end

    $timeformat(-12, 0, " ps", 12);
    run_test();
  end

endmodule : tb
