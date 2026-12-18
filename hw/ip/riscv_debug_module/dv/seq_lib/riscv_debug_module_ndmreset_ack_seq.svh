// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The system takes one reset request: it waits for ndmreset_req_o to rise and fall and for the
// debugger to read dmstatus once after the release, then acknowledges the reset with a pulse of
// ndmreset_ack_i
class riscv_debug_module_ndmreset_ack_seq extends uvm_sequence;
  `uvm_object_utils(riscv_debug_module_ndmreset_ack_seq)

  riscv_debug_module_env_cfg cfg;

  // Triggered by the debugger after its first dmstatus read that follows the release
  uvm_event m_released_read;

  // Cycles between that read and the acknowledgement
  rand int unsigned m_delay;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
endclass : riscv_debug_module_ndmreset_ack_seq


function riscv_debug_module_ndmreset_ack_seq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_ndmreset_ack_seq::body();
  `DV_SPINWAIT(wait (cfg.pins_vif.pins[PinNdmresetReqO]);, "ndmreset_req_o never rose",
               StepTimeoutNs)
  `DV_SPINWAIT(wait (!cfg.pins_vif.pins[PinNdmresetReqO]);, "ndmreset_req_o never fell",
               StepTimeoutNs)
  `DV_SPINWAIT(m_released_read.wait_trigger();,
               "the debugger never read dmstatus after the release", StepTimeoutNs)
  cfg.clk_rst_vif.wait_clks(m_delay);
  cfg.pins_vif.drive_pin(PinNdmresetAckI, 1'b1);
  cfg.clk_rst_vif.wait_clks(1);
  cfg.pins_vif.drive_pin(PinNdmresetAckI, 1'b0);
endtask : body
