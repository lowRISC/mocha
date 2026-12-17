// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// What the predictor expects of one transaction requested on a host port of the DUT: the device
// port that it reaches with its ID there, or a decode error from the crossbar
class axi_xbar_exp_item extends uvm_object;
  `uvm_object_utils(axi_xbar_exp_item)

  // The host port, direction, ID and address of the request
  int unsigned m_host;
  axi_dir_e    m_dir;
  id_t         m_id;
  addr_t       m_addr;

  // No rule of the address map matches m_addr, so the crossbar answers DECERR itself and no device
  // port sees the transaction
  bit m_decode_err;

  // The device port that the transaction reaches and its ID there, when m_decode_err is clear
  int unsigned m_device;
  id_t         m_dev_id;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : axi_xbar_exp_item


function axi_xbar_exp_item::new(string name = "");
  super.new(name);
endfunction : new

function string axi_xbar_exp_item::convert2string();
  return $sformatf("%0s from %0s, ID 0x%0h at 0x%0h, to %0s",
                   (m_dir == AXI_WRITE) ? "Write" : "Read", HostName[m_host], m_id, m_addr,
                   m_decode_err ? "no device" : DeviceName[m_device]);
endfunction : convert2string
