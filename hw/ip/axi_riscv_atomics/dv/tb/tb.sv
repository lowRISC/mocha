// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// AXI RISC-V atomics testbench with the top_chip_system configuration: an AXI manager agent drives
// the subordinate port of the DUT and an AXI subordinate agent answers its manager port
module tb;
  import uvm_pkg::*;
  import axi_riscv_atomics_test_pkg::*;

  `include "uvm_macros.svh"
  `include "axi/assign.svh"

  wire clk;
  wire rst_n;

  top_pkg::axi_dev_req_t  slv_req;
  top_pkg::axi_dev_resp_t slv_resp;
  top_pkg::axi_dev_req_t  mst_req;
  top_pkg::axi_dev_resp_t mst_resp;

  clk_rst_if clk_rst_if (.clk(clk), .rst_n(rst_n));

  AXI_BUS #(
    .AXI_ADDR_WIDTH (top_pkg::AxiAddrWidth ),
    .AXI_DATA_WIDTH (top_pkg::AxiDataWidth ),
    .AXI_ID_WIDTH   (top_pkg::AxiDevIdWidth),
    .AXI_USER_WIDTH (top_pkg::AxiUserWidth )
  ) dut_slv ();
  `AXI_ASSIGN_FROM_REQ(dut_slv, slv_req)
  `AXI_ASSIGN_TO_RESP(slv_resp, dut_slv)

  AXI_BUS #(
    .AXI_ADDR_WIDTH (top_pkg::AxiAddrWidth ),
    .AXI_DATA_WIDTH (top_pkg::AxiDataWidth ),
    .AXI_ID_WIDTH   (top_pkg::AxiDevIdWidth),
    .AXI_USER_WIDTH (top_pkg::AxiUserWidth )
  ) dut_mst ();
  `AXI_ASSIGN_TO_REQ(mst_req, dut_mst)
  `AXI_ASSIGN_FROM_RESP(dut_mst, mst_resp)

  axi_riscv_atomics_wrap #(
    .AXI_ADDR_WIDTH     (top_pkg::AxiAddrWidth ),
    .AXI_DATA_WIDTH     (top_pkg::AxiDataWidth ),
    .AXI_ID_WIDTH       (top_pkg::AxiDevIdWidth),
    .AXI_USER_WIDTH     (top_pkg::AxiUserWidth ),
    .AXI_MAX_WRITE_TXNS (1                     ),
    .RISCV_WORD_WIDTH   (64                    )
  ) dut (
    .clk_i  (clk    ),
    .rst_ni (rst_n  ),
    .slv    (dut_slv),
    .mst    (dut_mst)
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
  ) u_slv_axi_vip_if (
    .clk_i  (clk  ),
    .rst_ni (rst_n)
  );
  assign slv_req                   = u_slv_axi_vip_if.axi_req;
  assign u_slv_axi_vip_if.axi_resp = slv_resp;

  axi_vip_if #(
    .req_t     (top_pkg::axi_dev_req_t    ),
    .resp_t    (top_pkg::axi_dev_resp_t   ),
    .IdWidth   (top_pkg::AxiDevIdWidth    ),
    .AddrWidth (top_pkg::AxiAddrWidth     ),
    .DataWidth (top_pkg::AxiDataWidth     ),
    .UserWidth (top_pkg::AxiUserWidth     ),
    .IfMode    (axi_agent_pkg::Subordinate),
    .CfgScope  ("*.env.m_sub_agent"       )
  ) u_mst_axi_vip_if (
    .clk_i  (clk  ),
    .rst_ni (rst_n)
  );
  assign u_mst_axi_vip_if.axi_req = mst_req;
  assign mst_resp                 = u_mst_axi_vip_if.axi_resp;

  initial begin
    clk_rst_if.set_active();
    uvm_config_db#(virtual clk_rst_if)::set(null, "*", "clk_rst_vif", clk_rst_if);
    run_test();
  end
endmodule : tb
