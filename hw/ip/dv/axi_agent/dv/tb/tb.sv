// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// AXI agent self-test bench: a manager agent and a subordinate agent on one bus, with widths from
// +axi_data_width, +axi_id_width, +axi_addr_width and +axi_user_width.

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
    .bresp     (b_if.bresp        ),
    .arvalid   (ar_if.arvalid     ),
    .arready   (ar_if.arready     ),
    .araddr    (ar_if.araddr      ),
    .arlen     (ar_if.arlen       ),
    .arsize    (ar_if.arsize      ),
    .arburst   (ar_if.arburst     ),
    .arlock    (ar_if.arlock      ),
    .rvalid    (r_if.rvalid       ),
    .rready    (r_if.rready       ),
    .rresp     (r_if.rresp        ),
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

  assign u_agent_sub_if.aw_if.awvalid  = u_agent_mgr_if.aw_if.awvalid;
  assign u_agent_sub_if.aw_if.awid     = u_agent_mgr_if.aw_if.awid;
  assign u_agent_sub_if.aw_if.awaddr   = u_agent_mgr_if.aw_if.awaddr;
  assign u_agent_sub_if.aw_if.awregion = u_agent_mgr_if.aw_if.awregion;
  assign u_agent_sub_if.aw_if.awlen    = u_agent_mgr_if.aw_if.awlen;
  assign u_agent_sub_if.aw_if.awsize   = u_agent_mgr_if.aw_if.awsize;
  assign u_agent_sub_if.aw_if.awburst  = u_agent_mgr_if.aw_if.awburst;
  assign u_agent_sub_if.aw_if.awlock   = u_agent_mgr_if.aw_if.awlock;
  assign u_agent_sub_if.aw_if.awcache  = u_agent_mgr_if.aw_if.awcache;
  assign u_agent_sub_if.aw_if.awprot   = u_agent_mgr_if.aw_if.awprot;
  assign u_agent_sub_if.aw_if.awqos    = u_agent_mgr_if.aw_if.awqos;
  assign u_agent_sub_if.aw_if.awuser   = u_agent_mgr_if.aw_if.awuser;
  assign u_agent_mgr_if.aw_if.awready  = u_agent_sub_if.aw_if.awready;

  assign u_agent_sub_if.w_if.wvalid    = u_agent_mgr_if.w_if.wvalid;
  assign u_agent_sub_if.w_if.wdata     = u_agent_mgr_if.w_if.wdata;
  assign u_agent_sub_if.w_if.wstrb     = u_agent_mgr_if.w_if.wstrb;
  assign u_agent_sub_if.w_if.wlast     = u_agent_mgr_if.w_if.wlast;
  assign u_agent_sub_if.w_if.wuser     = u_agent_mgr_if.w_if.wuser;
  assign u_agent_mgr_if.w_if.wready    = u_agent_sub_if.w_if.wready;

  assign u_agent_mgr_if.b_if.bvalid    = u_agent_sub_if.b_if.bvalid;
  assign u_agent_mgr_if.b_if.bid       = u_agent_sub_if.b_if.bid;
  assign u_agent_mgr_if.b_if.bresp     = u_agent_sub_if.b_if.bresp;
  assign u_agent_mgr_if.b_if.buser     = u_agent_sub_if.b_if.buser;
  assign u_agent_sub_if.b_if.bready    = u_agent_mgr_if.b_if.bready;

  assign u_agent_sub_if.ar_if.arvalid  = u_agent_mgr_if.ar_if.arvalid;
  assign u_agent_sub_if.ar_if.arid     = u_agent_mgr_if.ar_if.arid;
  assign u_agent_sub_if.ar_if.araddr   = u_agent_mgr_if.ar_if.araddr;
  assign u_agent_sub_if.ar_if.arregion = u_agent_mgr_if.ar_if.arregion;
  assign u_agent_sub_if.ar_if.arlen    = u_agent_mgr_if.ar_if.arlen;
  assign u_agent_sub_if.ar_if.arsize   = u_agent_mgr_if.ar_if.arsize;
  assign u_agent_sub_if.ar_if.arburst  = u_agent_mgr_if.ar_if.arburst;
  assign u_agent_sub_if.ar_if.arlock   = u_agent_mgr_if.ar_if.arlock;
  assign u_agent_sub_if.ar_if.arcache  = u_agent_mgr_if.ar_if.arcache;
  assign u_agent_sub_if.ar_if.arprot   = u_agent_mgr_if.ar_if.arprot;
  assign u_agent_sub_if.ar_if.arqos    = u_agent_mgr_if.ar_if.arqos;
  assign u_agent_sub_if.ar_if.aruser   = u_agent_mgr_if.ar_if.aruser;
  assign u_agent_mgr_if.ar_if.arready  = u_agent_sub_if.ar_if.arready;

  assign u_agent_mgr_if.r_if.rvalid    = u_agent_sub_if.r_if.rvalid;
  assign u_agent_mgr_if.r_if.rid       = u_agent_sub_if.r_if.rid;
  assign u_agent_mgr_if.r_if.rdata     = u_agent_sub_if.r_if.rdata;
  assign u_agent_mgr_if.r_if.rresp     = u_agent_sub_if.r_if.rresp;
  assign u_agent_mgr_if.r_if.rlast     = u_agent_sub_if.r_if.rlast;
  assign u_agent_mgr_if.r_if.ruser     = u_agent_sub_if.r_if.ruser;
  assign u_agent_sub_if.r_if.rready    = u_agent_mgr_if.r_if.rready;

  initial begin
    int unsigned data_width;
    int unsigned id_width;
    int unsigned addr_width;
    int unsigned user_width;

    // Configure widths at run time to share one build
    data_width = 64;
    id_width   = 5;
    addr_width = 32;
    user_width = 2;
    void'($value$plusargs("axi_data_width=%0d", data_width));
    void'($value$plusargs("axi_id_width=%0d", id_width));
    void'($value$plusargs("axi_addr_width=%0d", addr_width));
    void'($value$plusargs("axi_user_width=%0d", user_width));

    // Match both instances' bus properties so width masks agree
    u_agent_mgr_if.set_if_mode(Manager);
    u_agent_sub_if.set_if_mode(Subordinate);
    u_agent_mgr_if.set_user_width(user_width);
    u_agent_mgr_if.set_id_width(id_width);
    u_agent_mgr_if.set_addr_width(addr_width);
    u_agent_mgr_if.set_data_width(data_width);
    u_agent_sub_if.set_user_width(user_width);
    u_agent_sub_if.set_id_width(id_width);
    u_agent_sub_if.set_addr_width(addr_width);
    u_agent_sub_if.set_data_width(data_width);

    agent_clk_rst_if.set_active();
    uvm_config_db#(virtual clk_rst_if)::set(null, "*.env*", "clk_rst_vif", agent_clk_rst_if);
    uvm_config_db#(axi_vif_t)::set(null, "*.env", "mgr_vif", u_agent_mgr_if);
    uvm_config_db#(axi_vif_t)::set(null, "*.env", "sub_vif", u_agent_sub_if);
    uvm_config_db#(virtual axi_agent_probe_if)::set(null, "*.env", "probe_vif",
                                                    u_agent_mgr_if.u_probe);

    $timeformat(-12, 0, " ps", 12);
    run_test();
  end

endmodule : tb
