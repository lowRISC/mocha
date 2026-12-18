// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The state of the debug module that the predictor keeps, from the debug spec 0.13.2 and the
// debug memory map. reset() gives the state after a reset of the wrapper, where the hart has been
// reset and has not acknowledged it.
class riscv_debug_module_dm_state extends uvm_object;
  `uvm_object_utils(riscv_debug_module_dm_state)

  // dmcontrol (3.12.2): dmactive, the halt request, the resume request until the hart acknowledges
  // it, ndmreset and hartsel
  bit        dmactive;
  bit        haltreq;
  bit        resumereq;
  bit        ndmreset;
  bit [19:0] hartsel;

  // The hart (3.5, 3.12.1): halted since its HALTED write, resumed since its RESUMING write, and
  // reset since the last ackhavereset
  bit halted;
  bit resumeack;
  bit havereset;

  // Whether the debug module waits for the hart to resume, which the flags byte of the hart
  // reports as resume. The go flag of a command and the mode flags come with the V2 tests.
  bit resume_pending;

  // Whether a non-debug module reset waits for its acknowledgement
  bit ndmreset_pending;

  // The writable fields of sbcs (3.12.18)
  bit [2:0] sbaccess;
  bit       sbreadonaddr;
  bit       sbreadondata;
  bit       sbautoincrement;

  // The debug enable the wrapper captured at the first clock after reset
  bit debug_en;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function void do_copy(uvm_object rhs);
  extern function string convert2string();

  // Class specific methods

  // Return to the state after a reset of the wrapper, with debug_en as captured
  extern function void reset(bit debug_en_captured);

  // Return to the state of an inactive debug module, which holds the reset values of everything
  // but dmactive (3.12.2)
  extern function void deactivate();
endclass : riscv_debug_module_dm_state


function riscv_debug_module_dm_state::new(string name = "");
  super.new(name);
endfunction : new

function void riscv_debug_module_dm_state::do_copy(uvm_object rhs);
  riscv_debug_module_dm_state rhs_;

  if (rhs == null) begin
    `uvm_fatal("do_copy", "Cannot copy from RHS: it is null.")
  end
  if (!$cast(rhs_, rhs)) begin
    `uvm_fatal("do_copy", "Cannot cast RHS: wrong type?")
  end
  super.do_copy(rhs);
  dmactive         = rhs_.dmactive;
  haltreq          = rhs_.haltreq;
  resumereq        = rhs_.resumereq;
  ndmreset         = rhs_.ndmreset;
  hartsel          = rhs_.hartsel;
  halted           = rhs_.halted;
  resumeack        = rhs_.resumeack;
  havereset        = rhs_.havereset;
  resume_pending   = rhs_.resume_pending;
  ndmreset_pending = rhs_.ndmreset_pending;
  sbaccess         = rhs_.sbaccess;
  sbreadonaddr     = rhs_.sbreadonaddr;
  sbreadondata     = rhs_.sbreadondata;
  sbautoincrement  = rhs_.sbautoincrement;
  debug_en         = rhs_.debug_en;
endfunction : do_copy

function string riscv_debug_module_dm_state::convert2string();
  return $sformatf({"dmactive %0b haltreq %0b resumereq %0b ndmreset %0b hartsel %0d halted %0b ",
                    "resumeack %0b havereset %0b resume_pending %0b ndmreset_pending %0b ",
                    "debug_en %0b"},
                   dmactive, haltreq, resumereq, ndmreset, hartsel, halted, resumeack, havereset,
                   resume_pending, ndmreset_pending, debug_en);
endfunction : convert2string

function void riscv_debug_module_dm_state::reset(bit debug_en_captured);
  dmactive = 1'b0;
  deactivate();
  havereset        = 1'b1;
  ndmreset_pending = 1'b0;
  debug_en         = debug_en_captured;
endfunction : reset

function void riscv_debug_module_dm_state::deactivate();
  haltreq          = 1'b0;
  resumereq        = 1'b0;
  ndmreset         = 1'b0;
  hartsel          = '0;
  halted           = 1'b0;
  resumeack        = 1'b0;
  // havereset stays: 3.2 lets an inactive module clear or keep it, and the module keeps it.
  // TODO(#980, item 12): V2 settles it.
  resume_pending   = 1'b0;
  // A reset request waiting for its acknowledgement stays: 3.12.2 says nothing of it, and the
  // pending latch of the module survives. TODO(#980, item 18): V2 settles it.
  sbaccess         = 3'd2;
  sbreadonaddr     = 1'b0;
  sbreadondata     = 1'b0;
  sbautoincrement  = 1'b0;
endfunction : deactivate
