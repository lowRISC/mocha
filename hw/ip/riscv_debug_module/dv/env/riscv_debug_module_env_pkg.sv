// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package riscv_debug_module_env_pkg;
  import uvm_pkg::*;
  import dv_utils_pkg::*;
  import dv_base_reg_pkg::*;
  import csr_utils_pkg::*;
  import jtag_agent_pkg::*;
  import jtag_dmi_agent_pkg::*;
  import jtag_rv_debugger_pkg::*;
  import axi_widths_pkg::*;
  import axi_agent_pkg::*;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  // JTAG identifier of the debug module TAP and length of its instruction register, as the OpenOCD
  // configurations of the chip give them (util/*-openocd-cfg.tcl)
  parameter bit [31:0]   DmJtagIdcode   = 32'h1200_1cdf;
  parameter int unsigned DmJtagIrLength = 5;

  // Versions of the specification that dtmcs (debug spec 0.13.2, 6.1.4) and dmstatus (3.12.1)
  // report
  parameter bit [3:0] DtmcsVersion    = 4'd1;
  parameter bit [3:0] DmstatusVersion = 4'd2;

  // Debug memory map, as offsets from the base address (debug-system.md "Debug Memory Map"). The
  // flags region holds one byte per hart and the ROM runs to the end of the memory.
  parameter bit [11:0] HaltedOffset      = 12'h100;
  parameter bit [11:0] GoingOffset       = 12'h108;
  parameter bit [11:0] ResumingOffset    = 12'h110;
  parameter bit [11:0] ExceptionOffset   = 12'h118;
  parameter bit [11:0] IntModeOffset     = 12'h120;
  parameter bit [11:0] CapModeOffset     = 12'h128;
  parameter bit [11:0] WhereToOffset     = 12'h300;
  parameter bit [11:0] AbstractCmdOffset = 12'h338;
  parameter bit [11:0] ProgBufOffset     = 12'h360;
  parameter bit [11:0] DataOffset        = 12'h380;
  parameter bit [11:0] FlagsOffset       = 12'h400;
  parameter bit [11:0] RomOffset         = 12'h800;
  parameter bit [11:0] RomResumeOffset   = 12'h808;
  parameter int unsigned DebugMemBytes   = 'h1000;

  // Number of 32-bit data and program buffer words of the memory map (0x380 to 0x387 and 0x360 to
  // 0x37f), which abstractcs reports as datacount and progbufsize
  parameter int unsigned NumDataWords    = 2;
  parameter int unsigned NumProgBufWords = 8;

  // The hart information the wrapper gives the debug module, as debug-system.md "Customization"
  // requires it: two scratch registers, the data registers in memory at DataOffset
  parameter bit [31:0] DmHartInfo = {8'h0, 4'd2, 3'h0, 1'b1, 4'(NumDataWords), DataOffset};

  // Bits of the flags byte of a hart, as the debug ROM reads them (debug_rom/debug_rom.S)
  // TODO(#980, item 3): only the ROM source documents the layout.
  parameter int unsigned FlagGo      = 0;
  parameter int unsigned FlagResume  = 1;
  parameter int unsigned FlagIntMode = 2;

  // The control and status pins of the wrapper that pins_if carries, inputs first
  typedef enum int unsigned {
    PinDebugEnI,
    PinNdmresetAckI,
    PinTestmodeI,
    PinTestRstNI,
    PinDebugReqO,
    PinNdmresetReqO,
    PinDebugEnO
  } dm_pin_e;
  parameter int unsigned NumPins = 7;

  // What an expectation of the predictor is for
  typedef enum int unsigned {
    ExpDtmRead,   // A DR scan of a DTM register other than dmi
    ExpDmi,       // A completed DMI access
    ExpDevAccess, // A completed transaction on the device port
    ExpSba,       // A system bus access, to pair with a transaction on the host port
    ExpPins       // The expected values of the status pins
  } exp_kind_e;

  // The checks that the scoreboard counts, which a test gives minimum counts for
  typedef enum int unsigned {
    ChkDtmIdcode,
    ChkDtmDtmcs,
    ChkDmiDmcontrolRead,
    ChkDmiDmstatusRead,
    ChkDmiDmstatusPendingRead, // A dmstatus read while an ndmreset waits for its acknowledgement
    ChkDmiDmstatusHaveresetRead, // A dmstatus read while the hart has been reset, unacknowledged
    ChkDmiDmstatusStickyRead, // A later dmstatus read with the hart still reset, unacknowledged
    ChkDmiDmstatusAckedRead, // The first dmstatus read after a write of ackhavereset
    ChkDmiDmstatusHaltedRead, // A dmstatus read with the hart halted and no request pending
    ChkDmiHartinfoRead,
    ChkDmiAbstractcsRead,
    ChkDmiSbcsResetRead, // A sbcs read with the presets, before any system bus access
    ChkDmiSbcsIdleRead, // A sbcs read with no system bus access in flight, after one
    ChkDmiSbcsDoneRead, // A sbcs read that shows the block idle after a system bus access
    ChkDmiSbcsBusyRead, // A sbcs read that shows the block busy
    ChkDmiOtherRead,
    ChkDmiWrite,
    ChkRomHaltRead,
    ChkRomResumeRead,
    ChkRomOtherRead,
    ChkFlagsRead,
    ChkDevOther,
    ChkHaltedWrite,
    ChkResumingWrite,
    ChkSbaRead,
    ChkSbaWrite,
    ChkDebugReqRise,
    ChkNdmresetReqRise
  } check_kind_e;

  // The status pins the predictor expects
  typedef struct packed {
    logic debug_req;
    logic ndmreset_req;
    logic debug_en_o;
  } pins_val_t;

  typedef bit [63:0] rom_word_t;
  typedef rom_word_t rom_image_t[];
  typedef bit [AxiMaxDataWidth-1:0] bus_data_t;

  `include "riscv_debug_module_sys_mem.svh"
  `include "riscv_debug_module_env_cfg.svh"
  `include "riscv_debug_module_pins_item.svh"
  `include "riscv_debug_module_pins_monitor.svh"
  `include "riscv_debug_module_dm_state.svh"
  `include "riscv_debug_module_exp_item.svh"
  `include "riscv_debug_module_predictor.svh"
  `include "riscv_debug_module_scoreboard.svh"
  `include "riscv_debug_module_env_cov.svh"
  `include "riscv_debug_module_env.svh"
endpackage : riscv_debug_module_env_pkg
