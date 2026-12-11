// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Answer every request on the TL-UL port of the DUT, in order, with random data after random delays
// as tl_device_seq does, and with the response and data integrity of tlul_pkg in d_user
class axi_to_tlul_device_seq extends tl_device_seq;
  `uvm_object_utils(axi_to_tlul_device_seq)

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Methods extending base methods from tl_device_seq
  // Answer any request: tlul_assert and the scoreboard judge it. The DUT makes a PutPartialData
  // with a mask that is not contiguous from sparse AXI write strobes, which TL-UL allows.
  extern function void randomize_rsp(tl_seq_item rsp);
  extern function void post_randomize_rsp(tl_seq_item rsp);
endclass : axi_to_tlul_device_seq


function axi_to_tlul_device_seq::new(string name = "");
  super.new(name);
endfunction : new

function void axi_to_tlul_device_seq::randomize_rsp(tl_seq_item rsp);
  rsp.disable_a_chan_protocol_constraint();
  rsp.param_c.constraint_mode(0);
  super.randomize_rsp(rsp);
endfunction : randomize_rsp

function void axi_to_tlul_device_seq::post_randomize_rsp(tl_seq_item rsp);
  tlul_pkg::tl_d2h_rsp_intg_t           payload;
  logic [tlul_pkg::D2HRspFullWidth-1:0] rsp_with_intg;
  tlul_pkg::tl_d_user_t                 user;

  super.post_randomize_rsp(rsp);
  // randomize_rsp() turns param_c off to accept any a_param, but d_param stays reserved
  rsp.d_param = 0;

  payload.opcode = tlul_pkg::tl_d_op_e'(rsp.d_opcode);
  payload.size   = rsp.d_size;
  payload.error  = rsp.d_error;
  rsp_with_intg  = prim_secded_pkg::prim_secded_inv_64_57_enc(
      tlul_pkg::D2HRspMaxWidth'(payload));
  user.rsp_intg  = rsp_with_intg[tlul_pkg::D2HRspFullWidth-1 -: tlul_pkg::D2HRspIntgWidth];
  user.data_intg = tlul_pkg::get_data_intg(rsp.d_data);
  rsp.d_user     = user;
endfunction : post_randomize_rsp
