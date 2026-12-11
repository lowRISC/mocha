// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// AXI to TL-UL converter testbench with the configuration of u_xbar_axi_to_tlul in
// top_chip_system: an AXI manager agent drives the AXI port of the DUT and a TL-UL agent in device
// mode answers its TL-UL port
module tb;
  import uvm_pkg::*;
  import prim_mubi_pkg::*;
  import axi_to_tlul_env_pkg::instr_type_vif_t;
  import axi_to_tlul_test_pkg::*;

  `include "uvm_macros.svh"

  wire clk;
  wire rst_n;

  wire [MuBi4Width-1:0] instr_type;

  top_pkg::axi_dev_req_t  axi_req;
  top_pkg::axi_dev_resp_t axi_resp;

  clk_rst_if clk_rst_if (.clk(clk), .rst_n(rst_n));
  pins_if #(.Width(MuBi4Width)) instr_type_if (.pins(instr_type));
  tl_if tl_if (.clk(clk), .rst_n(rst_n));

  axi_to_tlul #(
    .axi_req_t    (top_pkg::axi_dev_req_t    ),
    .axi_resp_t   (top_pkg::axi_dev_resp_t   ),
    .AxiAddrWidth (top_pkg::AxiAddrWidth     ),
    .AxiDataWidth (top_pkg::AxiDataWidth     ),
    .AxiIdWidth   (top_pkg::AxiDevIdWidth    ),
    .AxiUserWidth (top_pkg::AxiUserWidth     ),
    .aw_chan_t    (top_pkg::axi_dev_aw_chan_t),
    .w_chan_t     (top_pkg::axi_w_chan_t     ),
    .b_chan_t     (top_pkg::axi_dev_b_chan_t ),
    .ar_chan_t    (top_pkg::axi_dev_ar_chan_t),
    .r_chan_t     (top_pkg::axi_dev_r_chan_t ),
    .TlAddrWidth  (top_pkg::TL_AW            ),
    .TlDataWidth  (top_pkg::TL_DW            )
  ) dut (
    .clk_i        (clk                  ),
    .rst_ni       (rst_n                ),
    .axi_req_i    (axi_req              ),
    .axi_resp_o   (axi_resp             ),
    .instr_type_i (mubi4_t'(instr_type) ),
    .tl_o         (tl_if.h2d            ),
    .tl_i         (tl_if.d2h            )
  );

  axi_vip_if #(
    .req_t     (top_pkg::axi_dev_req_t ),
    .resp_t    (top_pkg::axi_dev_resp_t),
    .IdWidth   (top_pkg::AxiDevIdWidth ),
    .AddrWidth (top_pkg::AxiAddrWidth  ),
    .DataWidth (top_pkg::AxiDataWidth  ),
    .UserWidth (top_pkg::AxiUserWidth  ),
    .IfMode    (axi_agent_pkg::Manager ),
    .CfgScope  ("*.env.m_mgr_agent"    )
  ) u_axi_vip_if (
    .clk_i  (clk  ),
    .rst_ni (rst_n)
  );
  assign axi_req               = u_axi_vip_if.axi_req;
  assign u_axi_vip_if.axi_resp = axi_resp;

  initial begin
    clk_rst_if.set_active();
    uvm_config_db#(virtual clk_rst_if)::set(null, "*", "clk_rst_vif", clk_rst_if);
    uvm_config_db#(virtual tl_if)::set(null, "*.env.m_tl_agent", "vif", tl_if);
    uvm_config_db#(instr_type_vif_t)::set(null, "*", "instr_type_vif", instr_type_if);
    run_test();
  end
endmodule : tb
