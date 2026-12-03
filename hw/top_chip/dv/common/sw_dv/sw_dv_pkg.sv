// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// SW-DV window layout, shared by every testbench that attaches a `sim_sram_axi_sink` to the
// dedicated SwDvWindow crossbar port. The UVM top (`tb.sv`) and the Verilator top
// (`top_chip_verilator.sv`) both take the offsets from here so the two cannot drift apart, and
// they must stay in step with the register layout in `sw/device/lib/hal/dv.h`.
//
// The sw_test_status_if and sw_logger_if monitors only sample the low 32 bits of the 64-bit AXI
// write data (req.w.data[31:0], enforced by the DataUpperBitsZero_A assertion in
// sim_sram_axi_if). A 32-bit store must land in that lane, so written locations (test status,
// log) sit at 8-byte aligned offsets; a store to offset 4 would land in the upper lane and be
// missed. HW_ID is read-only, so it can sit at offset 4 (the sink returns it on the read-data
// upper half resp.r.data[63:32]). The log takes the 0x8 slot rather than sharing with HW_ID so it
// has room to grow to 8 bytes for 64-bit values.
package sw_dv_pkg;

  // The window base and size come from the crossbar device map in top_pkg, so a change to the
  // memory map cannot leave the testbenches pointing at the old address
  parameter bit [63:0] SW_DV_BASE_ADDR_64 = top_pkg::SwDvWindowBase;
  parameter bit [63:0] SW_DV_SIZE_64      = top_pkg::SwDvWindowLength;

  parameter bit [31:0] SW_DV_START_ADDR       = SW_DV_BASE_ADDR_64[31:0];
  parameter bit [31:0] SW_DV_SIZE             = SW_DV_SIZE_64[31:0];
  parameter bit [31:0] SW_DV_TEST_STATUS_ADDR = SW_DV_START_ADDR + 'h00;
  parameter bit [31:0] SW_DV_HW_ID_ADDR       = SW_DV_START_ADDR + 'h04;
  parameter bit [31:0] SW_DV_LOG_ADDR         = SW_DV_START_ADDR + 'h08;

endpackage : sw_dv_pkg
