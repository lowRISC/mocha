// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package top_chip_dv_env_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import csr_utils_pkg::*;
  import dv_base_reg_pkg::*;
  import mem_bkdr_util_pkg::*;
  import rom_ctrl_bkdr_util_pkg::rom_ctrl_bkdr_util;
  import sw_test_status_pkg::*;
  import uart_agent_pkg::*;
  import spi_agent_pkg::*;
  import gpio_env_pkg::NUM_GPIOS;
  import i2c_reg_pkg::FifoDepth;
  import i2c_pkg::*;
  import axi_agent_pkg::*;
  import top_chip_ral_pkg::*;

  // Macro includes
  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  typedef enum {
    ChipMemROM,
    ChipMemSRAM,
    ChipMemDRAM
  } chip_mem_e;

  typedef chip_mem_e chip_mem_list_t[$];

  // Local Address Map Struct
  typedef struct {
    string     subordinate_name;
    bit [63:0] start_addr;
    bit [63:0] end_addr;
  } axi_addr_range_t;

  // Generate the list of all chip_mem_e values, this helps to simplify iterating over them with
  // foreach loops.
  const chip_mem_list_t CHIP_MEM_LIST = chip_mem_values();

  function automatic chip_mem_list_t chip_mem_values;
    chip_mem_list_t list;
    chip_mem_e      tmp = tmp.first;
    do begin
      list.push_back(tmp);
      tmp = tmp.next;
    end while (tmp != tmp.first);
    return list;
  endfunction : chip_mem_values

  // 1 GHz System clock
  parameter int unsigned SysClkFreq = 1_000_000_000;
  // 50 MHz Peripheral clock
  parameter int unsigned PeriClkFreq = 50_000_000;

  // SW-DV special locations for test status, logging, and platform identification. The layout
  // itself lives in sw_dv_pkg, which the Verilator testbench uses too, and is re-exported here so
  // that the environment and the sequences keep referring to the SW_DV_* names.
  parameter bit [31:0] SW_DV_START_ADDR       = sw_dv_pkg::SW_DV_START_ADDR;
  parameter bit [31:0] SW_DV_SIZE             = sw_dv_pkg::SW_DV_SIZE;
  parameter bit [31:0] SW_DV_TEST_STATUS_ADDR = sw_dv_pkg::SW_DV_TEST_STATUS_ADDR;
  parameter bit [31:0] SW_DV_HW_ID_ADDR       = sw_dv_pkg::SW_DV_HW_ID_ADDR;
  parameter bit [31:0] SW_DV_LOG_ADDR         = sw_dv_pkg::SW_DV_LOG_ADDR;

  // The one location that differs between the two testbenches: it is how the SW tells which
  // platform it is running on.
  parameter bit [31:0] SW_DV_HW_ID            = top_pkg::HwIdSimUvm;

  // File includes
  `include "mem_clear_util.sv"
  `include "top_chip_dv_env_cfg.sv"
  `include "top_chip_dv_env_cov.sv"
  `include "top_chip_dv_virtual_sequencer.sv"
  `include "top_chip_dv_axi_scoreboard.sv"
  `include "top_chip_dv_env.sv"
  `include "top_chip_dv_vseq_list.sv"
endpackage : top_chip_dv_env_pkg
