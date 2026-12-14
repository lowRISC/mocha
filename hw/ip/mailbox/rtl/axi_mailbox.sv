// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`include "prim_assert.sv"

module axi_mailbox #(
  parameter int unsigned AxiAddrWidth    = 32'd0,
  parameter int unsigned AxiDataWidth    = 32'd0,
  parameter int unsigned AxiDevIdWidth   = 32'd0,
  parameter int unsigned AxiIdWidth      = 32'd0,
  parameter int unsigned AxiUserWidth    = 32'd0,
  parameter int unsigned Depth           = 32'd0,
  parameter type         addr_t          = logic,
  parameter type         axi_req_t       = logic,
  parameter type         axi_resp_t      = logic,
  parameter type         axi_dev_req_t   = logic,
  parameter type         axi_dev_resp_t  = logic,
  parameter type         axi_lite_req_t  = logic,
  parameter type         axi_lite_resp_t = logic,
  parameter addr_t       MainBaseAddr    = 0,
  parameter addr_t       ExtBaseAddr     = 0
) (
  // Clock, reset and testmode enable.
  input  logic clk_i,
  input  logic rst_ni,
  input  logic test_i,

  // AXI requests and responses.
  input  axi_dev_req_t  main_req_i,
  output axi_dev_resp_t main_resp_o,
  input  axi_req_t      ext_req_i,
  output axi_resp_t     ext_resp_o,

  // Interrupts.
  output logic main_irq_o,
  output logic ext_irq_o
);

  // Define AXI Lite signals.
  axi_lite_req_t  main_req;
  axi_lite_resp_t main_resp;
  axi_lite_req_t  ext_req;
  axi_lite_resp_t ext_resp;

  // Mailbox: main AXI to AXI Lite adapter.
  axi_to_axi_lite #(
    .AxiAddrWidth   ( AxiAddrWidth    ),
    .AxiDataWidth   ( AxiDataWidth    ),
    .AxiIdWidth     ( AxiDevIdWidth   ),
    .AxiUserWidth   ( AxiUserWidth    ),
    .AxiMaxWriteTxns( 32'd1           ),
    .AxiMaxReadTxns ( 32'd1           ),
    .FullBW         ( 32'd1           ), // TODO: Tune me
    .FallThrough    ( 32'd0           ), // TODO: Tune me
    .full_req_t     ( axi_dev_req_t   ),
    .full_resp_t    ( axi_dev_resp_t  ),
    .lite_req_t     ( axi_lite_req_t  ),
    .lite_resp_t    ( axi_lite_resp_t )
  ) u_axi_to_axi_lite_mailbox_main (
    .clk_i      (clk_i),
    .rst_ni     (rst_ni),
    .test_i     (test_i),
    .slv_req_i  (main_req_i),
    .slv_resp_o (main_resp_o),
    .mst_req_o  (main_req),
    .mst_resp_i (main_resp)
  );

  // Mailbox: external AXI to AXI Lite adapter.
  axi_to_axi_lite #(
    .AxiAddrWidth   ( AxiAddrWidth    ),
    .AxiDataWidth   ( AxiDataWidth    ),
    .AxiIdWidth     ( AxiIdWidth      ),
    .AxiUserWidth   ( AxiUserWidth    ),
    .AxiMaxWriteTxns( 32'd1           ),
    .AxiMaxReadTxns ( 32'd1           ),
    .FullBW         ( 32'd1           ), // TODO: Tune me
    .FallThrough    ( 32'd0           ), // TODO: Tune me
    .full_req_t     ( axi_req_t       ),
    .full_resp_t    ( axi_resp_t      ),
    .lite_req_t     ( axi_lite_req_t  ),
    .lite_resp_t    ( axi_lite_resp_t )
  ) u_axi_to_axi_lite_mailbox_ext (
    .clk_i      (clk_i),
    .rst_ni     (rst_ni),
    .test_i     (test_i),
    .slv_req_i  (ext_req_i),
    .slv_resp_o (ext_resp_o),
    .mst_req_o  (ext_req),
    .mst_resp_i (ext_resp)
  );

  // AXI lite mailbox instantiation.
  axi_lite_mailbox #(
    .MailboxDepth ( Depth           ),
    .AxiAddrWidth ( AxiAddrWidth    ),
    .AxiDataWidth ( AxiDataWidth    ),
    .req_lite_t   ( axi_lite_req_t  ),
    .resp_lite_t  ( axi_lite_resp_t ),
    .addr_t       ( addr_t          )
  ) u_axi_lite_mailbox (
    .clk_i       (clk_i),
    .rst_ni      (rst_ni),
    .test_i      (test_i),
    .slv_reqs_i  ({ ext_req, main_req }),
    .slv_resps_o ({ ext_resp, main_resp }),
    .irq_o       ({ ext_irq_o, main_irq_o }),
    .base_addr_i ({ ExtBaseAddr, MainBaseAddr })
  );

  // Assert outputs are known.
  `ASSERT_KNOWN(MainAwReadyKnownO_A, main_resp_o.aw_ready)
  `ASSERT_KNOWN(MainWReadyKnownO_A, main_resp_o.w_ready)
  `ASSERT_KNOWN(MainArReadyKnownO_A, main_resp_o.ar_ready)
  `ASSERT_KNOWN(MainBValidKnownO_A, main_resp_o.b_valid)
  `ASSERT_KNOWN(MainRValidKnownO_A, main_resp_o.r_valid)
  `ASSERT_KNOWN_IF(MainBKnownO_A, main_resp_o.b, main_resp_o.b_valid)
  `ASSERT_KNOWN_IF(MainRKnownO_A, main_resp_o.r, main_resp_o.r_valid)

  `ASSERT_KNOWN(ExtAwReadyKnownO_A, ext_resp_o.aw_ready)
  `ASSERT_KNOWN(ExtWReadyKnownO_A, ext_resp_o.w_ready)
  `ASSERT_KNOWN(ExtArReadyKnownO_A, ext_resp_o.ar_ready)
  `ASSERT_KNOWN(ExtBValidKnownO_A, ext_resp_o.b_valid)
  `ASSERT_KNOWN(ExtRValidKnownO_A, ext_resp_o.r_valid)
  `ASSERT_KNOWN_IF(ExtBKnownO_A, ext_resp_o.b, ext_resp_o.b_valid)
  `ASSERT_KNOWN_IF(ExtRKnownO_A, ext_resp_o.r, ext_resp_o.r_valid)

  `ASSERT_KNOWN(MainIrqKnownO_A, main_irq_o)
  `ASSERT_KNOWN(ExtIrqKnownO_A, ext_irq_o)
endmodule
