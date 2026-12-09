// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`include "top_chip_dv_base_vseq.sv"
`include "top_chip_dv_uart_tx_rx_vseq.sv"
`include "top_chip_dv_gpio_smoke_vseq.sv"
`include "top_chip_dv_i2c_tx_rx_vseq.sv"
`include "top_chip_dv_i2c_host_tx_rx_vseq.sv"
`include "top_chip_dv_dv_log_smoketest_vseq.sv"
`include "top_chip_dv_i2c_device_tx_rx_vseq.sv"
`include "top_chip_dv_spi_device_smoke_vseq.sv"
`include "top_chip_dv_spi_host_smoke_vseq.sv"
`include "top_chip_dv_axi_xbar_smoke_vseq.svh"
`include "top_chip_dv_axi_driver_smoke_vseq.sv"
`include "top_chip_dv_mem_bkdr_access_vseq.svh"
`include "top_chip_dv_test_framework_fail_vseq.svh"
`include "top_chip_dv_cva6_smoke_vseq.svh"
`include "top_chip_dv_tl_xbar_smoke_vseq.svh"
`include "top_chip_dv_rom_ctrl_integrity_check_vseq.svh"
`include "top_chip_dv_mailbox_ext_tx_rx_vseq.svh"
`include "top_chip_dv_rv_dm_jtag_vseq.svh"
`include "top_chip_dv_tagctrl_smoke_vseq.svh"
`include "top_chip_dv_pwrmgr_smoke_vseq.svh"
