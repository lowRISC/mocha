// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// An access to the configuration subordinate (tag_controller.adoc:230-519)
class tagctrl_cfg_exp extends tagctrl_exp;
  `uvm_object_utils(tagctrl_cfg_exp)

  bit [11:0] offset;

  // A read returns a value in [lo, hi] aligned to align; unchecked unless check_value is set
  bit        check_value;
  bit [63:0] lo, hi;
  bit [63:0] align = 1;

  // A status read shows one of states, Locked as locked, and, if check_error is set, no error
  bit        is_status;
  bit [3:0]  states;
  bit        locked;
  bit        check_error;

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_cfg_exp");

  // Class specific methods
  // tag_controller.adoc:303: every access answers OKAY, including a write to a read-only register
  extern function void compare(axi_mon_item item, ref string errors[$]);

  // tag_controller.adoc:306-326: reserved bits read 0, Locked shows the lock, and exactly one state
  // bit is set
  extern local function void compare_status(bit [63:0] data, ref string errors[$]);
endclass : tagctrl_cfg_exp


function tagctrl_cfg_exp::new(string name = "tagctrl_cfg_exp");
  super.new(name);
endfunction : new

function void tagctrl_cfg_exp::compare(axi_mon_item item, ref string errors[$]);
  axi_mon_write_item wr;
  axi_mon_read_item  rd;
  logic [63:0]       data;

  if ($cast(wr, item)) begin
    if (wr.m_bresp !== RespOkay) begin
      errors.push_back($sformatf("write to 0x%03h answered %0d, expected OKAY", offset,
                                 wr.m_bresp));
    end
    return;
  end
  void'($cast(rd, item));
  if (rd.m_rresp[0] !== RespOkay) begin
    errors.push_back($sformatf("read of 0x%03h answered %0d, expected OKAY", offset,
                               rd.m_rresp[0]));
  end
  data = rd.m_rdata[0][63:0];
  if ($isunknown(data)) begin
    errors.push_back($sformatf("read of 0x%03h returned 0x%016h with X or Z bits", offset,
                               data));
  end else if (is_status) begin
    compare_status(data, errors);
  end else if (check_value && lo == hi && data != lo) begin
    errors.push_back($sformatf("read of 0x%03h returned 0x%016h, expected 0x%016h", offset,
                               data, lo));
  end else if (check_value && (data < lo || data > hi)) begin
    errors.push_back($sformatf("read of 0x%03h returned 0x%016h, expected 0x%016h to 0x%016h",
                               offset, data, lo, hi));
  end else if (check_value && data % align != 0) begin
    errors.push_back($sformatf("read of 0x%03h returned 0x%016h, not aligned to %0d bytes",
                               offset, data, align));
  end
endfunction : compare

function void tagctrl_cfg_exp::compare_status(bit [63:0] data, ref string errors[$]);
  bit [3:0] st = data[3:0];
  if (data & StatusReservedMask) begin
    errors.push_back($sformatf("status 0x%016h sets reserved bits", data));
  end
  if (data[StatusLocked] != locked) begin
    errors.push_back($sformatf("status 0x%016h: Locked is %0d, expected %0d", data,
                               data[StatusLocked], locked));
  end
  if (check_error && (data & StatusErrorMask)) begin
    errors.push_back($sformatf("status 0x%016h: error %0d, expected 0", data, data[23:16]));
  end
  if ($countones(st) != 1) begin
    errors.push_back($sformatf("status 0x%016h: state bits are not one-hot", data));
  end else if (!(st & states)) begin
    errors.push_back($sformatf("status 0x%016h: state bits 0b%04b, expected one of 0b%04b",
                               data, st, states));
  end
endfunction : compare_status
