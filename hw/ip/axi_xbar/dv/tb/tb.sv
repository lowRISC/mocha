// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// AXI crossbar testbench with the configuration and the address map of u_axi_xbar in
// top_chip_system: an AXI manager agent drives each host port of the DUT and an AXI subordinate
// agent answers each device port
module tb;
  import uvm_pkg::*;
  import axi_xbar_env_pkg::*;
  import axi_xbar_test_pkg::*;

  `include "uvm_macros.svh"

  // The configuration of u_axi_xbar in top_chip_system.sv
  localparam axi_pkg::xbar_cfg_t XbarCfg = '{
    NoSlvPorts:         NumHosts,
    NoMstPorts:         NumDevices,
    MaxMstTrans:        32'd10,
    MaxSlvTrans:        32'd6,
    FallThrough:        1'b0,
    LatencyMode:        axi_pkg::CUT_ALL_AX,
    PipelineStages:     32'd1,
    AxiIdWidthSlvPorts: top_pkg::AxiIdWidth,
    AxiIdUsedSlvPorts:  32'd1,
    UniqueIds:          1'b0,
    AxiAddrWidth:       top_pkg::AxiAddrWidth,
    AxiDataWidth:       top_pkg::AxiDataWidth,
    NoAddrRules:        NumAddrRules
  };

  // The address map of u_axi_xbar in top_chip_system.sv
  localparam addr_map_t AddrMap = '{
    '{idx:        top_pkg::RomCtrlMem,
      start_addr: top_pkg::RomCtrlMemBase,
      end_addr:   top_pkg::RomCtrlMemBase + top_pkg::RomCtrlMemLength},
    '{idx:        top_pkg::SRAM,
      start_addr: top_pkg::SRAMBase,
      end_addr:   top_pkg::SRAMBase + top_pkg::SRAMLength},
    '{idx:        top_pkg::DM_DEV,
      start_addr: top_pkg::DebugMemBase,
      end_addr:   top_pkg::DebugMemBase + top_pkg::DebugMemLength},
    '{idx:        top_pkg::Mailbox,
      start_addr: top_pkg::MailboxBase,
      end_addr:   top_pkg::MailboxBase + top_pkg::MailboxLength},
    '{idx:        top_pkg::TopPortInterface,
      start_addr: top_pkg::TopPortInterfaceBase,
      end_addr:   top_pkg::TopPortInterfaceBase + top_pkg::TopPortInterfaceLength},
    '{idx:        top_pkg::SwDvWindow,
      start_addr: top_pkg::SwDvWindowBase,
      end_addr:   top_pkg::SwDvWindowBase + top_pkg::SwDvWindowLength},
    '{idx:        top_pkg::RestOfChip,
      start_addr: top_pkg::RestOfChipBase,
      end_addr:   top_pkg::RestOfChipBase + top_pkg::RestOfChipLength},
    '{idx:        top_pkg::TlCrossbar,
      start_addr: top_pkg::TlCrossbarBase,
      end_addr:   top_pkg::TlCrossbarBase + top_pkg::TlCrossbarLength},
    '{idx:        top_pkg::DRAM,
      start_addr: top_pkg::DRAMBase,
      end_addr:   top_pkg::DRAMBase + top_pkg::DRAMUsableLength}
  };

  wire clk;
  wire rst_n;

  top_pkg::axi_req_t      [NumHosts-1:0]   host_req;
  top_pkg::axi_resp_t     [NumHosts-1:0]   host_resp;
  top_pkg::axi_dev_req_t  [NumDevices-1:0] dev_req;
  top_pkg::axi_dev_resp_t [NumDevices-1:0] dev_resp;

  clk_rst_if clk_rst_if (.clk(clk), .rst_n(rst_n));

  axi_xbar #(
    .Cfg          (XbarCfg                   ),
    .ATOPs        (1'b1                      ),
    .slv_aw_chan_t(top_pkg::axi_aw_chan_t    ),
    .mst_aw_chan_t(top_pkg::axi_dev_aw_chan_t),
    .w_chan_t     (top_pkg::axi_w_chan_t     ),
    .slv_b_chan_t (top_pkg::axi_b_chan_t     ),
    .mst_b_chan_t (top_pkg::axi_dev_b_chan_t ),
    .slv_ar_chan_t(top_pkg::axi_ar_chan_t    ),
    .mst_ar_chan_t(top_pkg::axi_dev_ar_chan_t),
    .slv_r_chan_t (top_pkg::axi_r_chan_t     ),
    .mst_r_chan_t (top_pkg::axi_dev_r_chan_t ),
    .slv_req_t    (top_pkg::axi_req_t        ),
    .slv_resp_t   (top_pkg::axi_resp_t       ),
    .mst_req_t    (top_pkg::axi_dev_req_t    ),
    .mst_resp_t   (top_pkg::axi_dev_resp_t   ),
    .rule_t       (axi_pkg::xbar_rule_64_t   )
  ) dut (
    .clk_i                (clk      ),
    .rst_ni               (rst_n    ),
    .test_i               (1'b0     ),
    .slv_ports_req_i      (host_req ),
    .slv_ports_resp_o     (host_resp),
    .mst_ports_req_o      (dev_req  ),
    .mst_ports_resp_i     (dev_resp ),
    .addr_map_i           (AddrMap  ),
    .en_default_mst_port_i('0       ),
    .default_mst_port_i   ('0       )
  );

  for (genvar i = 0; i < NumHosts; i++) begin : gen_host
    axi_vip_if #(
      .req_t     (top_pkg::axi_req_t                  ),
      .resp_t    (top_pkg::axi_resp_t                 ),
      .IdWidth   (top_pkg::AxiIdWidth                 ),
      .AddrWidth (top_pkg::AxiAddrWidth               ),
      .DataWidth (top_pkg::AxiDataWidth               ),
      .UserWidth (top_pkg::AxiUserWidth               ),
      .IfMode    (axi_agent_pkg::Manager              ),
      .CfgScope  ({"*.env.m_host_agent_", HostName[i]})
    ) u_axi_vip_if (
      .clk_i  (clk  ),
      .rst_ni (rst_n)
    );
    assign host_req[i]           = u_axi_vip_if.axi_req;
    assign u_axi_vip_if.axi_resp = host_resp[i];
  end : gen_host

  for (genvar i = 0; i < NumDevices; i++) begin : gen_dev
    axi_vip_if #(
      .req_t     (top_pkg::axi_dev_req_t               ),
      .resp_t    (top_pkg::axi_dev_resp_t              ),
      .IdWidth   (top_pkg::AxiDevIdWidth               ),
      .AddrWidth (top_pkg::AxiAddrWidth                ),
      .DataWidth (top_pkg::AxiDataWidth                ),
      .UserWidth (top_pkg::AxiUserWidth                ),
      .IfMode    (axi_agent_pkg::Subordinate           ),
      .CfgScope  ({"*.env.m_dev_agent_", DeviceName[i]})
    ) u_axi_vip_if (
      .clk_i  (clk  ),
      .rst_ni (rst_n)
    );
    assign u_axi_vip_if.axi_req = dev_req[i];
    assign dev_resp[i]          = u_axi_vip_if.axi_resp;
  end : gen_dev

  initial begin
    clk_rst_if.set_active();
    uvm_config_db#(virtual clk_rst_if)::set(null, "*", "clk_rst_vif", clk_rst_if);
    uvm_config_db#(addr_map_t)::set(null, "*", "addr_map", AddrMap);
    run_test();
  end
endmodule : tb
