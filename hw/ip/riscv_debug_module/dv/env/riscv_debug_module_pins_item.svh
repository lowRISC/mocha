// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The control and status pins of the wrapper as the pins monitor sampled them at a clock edge
class riscv_debug_module_pins_item extends uvm_sequence_item;
  `uvm_object_utils(riscv_debug_module_pins_item)

  // The pins, indexed by dm_pin_e, four-state so that an unknown output reaches the scoreboard
  logic [NumPins-1:0] m_pins;

  // Set on the sample of the first clock edge after reset, where the wrapper captures debug_en_i
  bit m_reset_release;

  // Whether this is the sample that follows the reset release, published whether or not the pins
  // changed, since the captured enable shows from that clock
  bit m_after_release;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();

  // Class specific methods
  extern function logic pin(dm_pin_e p);

  // Return the status pins
  extern function pins_val_t status();
endclass : riscv_debug_module_pins_item


function riscv_debug_module_pins_item::new(string name = "");
  super.new(name);
endfunction : new

function string riscv_debug_module_pins_item::convert2string();
  return $sformatf({"debug_en_i %0b ndmreset_ack_i %0b debug_req_o %0b ndmreset_req_o %0b ",
                    "debug_en_o %0b%0s"},
                   pin(PinDebugEnI), pin(PinNdmresetAckI), pin(PinDebugReqO), pin(PinNdmresetReqO),
                   pin(PinDebugEnO), m_reset_release ? " at the reset release" : "");
endfunction : convert2string

function logic riscv_debug_module_pins_item::pin(dm_pin_e p);
  return m_pins[p];
endfunction : pin

function pins_val_t riscv_debug_module_pins_item::status();
  return '{debug_req: m_pins[PinDebugReqO], ndmreset_req: m_pins[PinNdmresetReqO],
           debug_en_o: m_pins[PinDebugEnO]};
endfunction : status
