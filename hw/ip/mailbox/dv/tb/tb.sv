// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Mailbox testbench with the top_chip_system configuration and one AXI manager agent per port
module tb;
  import uvm_pkg::*;
  import mailbox_env_pkg::*;
  import mailbox_test_pkg::*;

  `include "uvm_macros.svh"

  wire                clk;
  wire                rst_n;
  wire [NumPorts-1:0] irq;

  top_pkg::axi_dev_req_t  main_req;
  top_pkg::axi_dev_resp_t main_resp;
  top_pkg::axi_req_t      ext_req;
  top_pkg::axi_resp_t     ext_resp;

  clk_rst_if clk_rst_if (.clk(clk), .rst_n(rst_n));
  pins_if #(NumPorts) intr_if (.pins(irq));

  axi_mailbox #(
    .AxiAddrWidth    (top_pkg::AxiAddrWidth      ),
    .AxiDataWidth    (top_pkg::AxiDataWidth      ),
    .AxiDevIdWidth   (top_pkg::AxiDevIdWidth     ),
    .AxiIdWidth      (top_pkg::AxiIdWidth        ),
    .AxiUserWidth    (top_pkg::AxiUserWidth      ),
    .Depth           (MailboxDepth               ),
    .addr_t          (top_pkg::addr_t            ),
    .axi_req_t       (top_pkg::axi_req_t         ),
    .axi_resp_t      (top_pkg::axi_resp_t        ),
    .axi_dev_req_t   (top_pkg::axi_dev_req_t     ),
    .axi_dev_resp_t  (top_pkg::axi_dev_resp_t    ),
    .axi_lite_req_t  (top_pkg::axi_lite_req_t    ),
    .axi_lite_resp_t (top_pkg::axi_lite_resp_t   ),
    .MainBaseAddr    (top_pkg::MailboxBase       ),
    .ExtBaseAddr     (top_pkg::MailboxExtBaseAddr)
  ) dut (
    .clk_i       (clk          ),
    .rst_ni      (rst_n        ),
    .test_i      (1'b0         ),
    .main_req_i  (main_req     ),
    .main_resp_o (main_resp    ),
    .ext_req_i   (ext_req      ),
    .ext_resp_o  (ext_resp     ),
    .main_irq_o  (irq[PortMain]),
    .ext_irq_o   (irq[PortExt] )
  );

  // The main port is a crossbar device port, which carries the wider device-side ID
  axi_vip_if #(
    .req_t     (top_pkg::axi_dev_req_t                     ),
    .resp_t    (top_pkg::axi_dev_resp_t                    ),
    .IdWidth   (top_pkg::AxiDevIdWidth                     ),
    .AddrWidth (top_pkg::AxiAddrWidth                      ),
    .DataWidth (top_pkg::AxiDataWidth                      ),
    .UserWidth (top_pkg::AxiUserWidth                      ),
    .IfMode    (axi_agent_pkg::Manager                     ),
    .CfgScope  ({"*.env.m_axi_agent_", PortName[PortMain]})
  ) u_axi_vip_if_main (
    .clk_i  (clk  ),
    .rst_ni (rst_n)
  );

  assign main_req                   = u_axi_vip_if_main.axi_req;
  assign u_axi_vip_if_main.axi_resp = main_resp;

  axi_vip_if #(
    .req_t     (top_pkg::axi_req_t                        ),
    .resp_t    (top_pkg::axi_resp_t                       ),
    .IdWidth   (top_pkg::AxiIdWidth                       ),
    .AddrWidth (top_pkg::AxiAddrWidth                     ),
    .DataWidth (top_pkg::AxiDataWidth                     ),
    .UserWidth (top_pkg::AxiUserWidth                     ),
    .IfMode    (axi_agent_pkg::Manager                    ),
    .CfgScope  ({"*.env.m_axi_agent_", PortName[PortExt]})
  ) u_axi_vip_if_ext (
    .clk_i  (clk  ),
    .rst_ni (rst_n)
  );

  assign ext_req                   = u_axi_vip_if_ext.axi_req;
  assign u_axi_vip_if_ext.axi_resp = ext_resp;

  initial begin
    clk_rst_if.set_active();
    uvm_config_db#(virtual clk_rst_if)::set(null, "*", "clk_rst_vif", clk_rst_if);
    uvm_config_db#(virtual pins_if #(NumPorts))::set(null, "*", "intr_vif", intr_if);
    run_test();
  end
endmodule : tb
