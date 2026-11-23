// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// One access on the configuration or the tagged subordinate, run by tagctrl_access_seq
class tagctrl_op extends uvm_object;
  `uvm_object_utils(tagctrl_op)

  rand tagctrl_port_e   port;
  rand bit              write;
  rand bit [AxiIdWidth-1:0] id;
  rand bit [63:0]       addr;
  rand bit [7:0]        len;
  rand bit [2:0]        size;
  rand burst_e          burst;

  // Per beat, with the byte at the beat's address least significant
  rand bit [63:0]       wdata[];
  rand bit [7:0]        wstrb[];
  rand bit              wuser[];

  // Read data of each beat once the access has completed, addressed byte least significant
  bit [63:0]            rdata[$];

  constraint beats_c {
    wdata.size() == len + 1;
    wstrb.size() == len + 1;
    wuser.size() == len + 1;
  }

  // INCR bursts of up to 16 beats, every strobe set
  constraint axi_c {
    size <= $clog2(BusBytes);
    len < 16;
    burst == BurstIncr;
    ((addr[11:0] >> size) + len + 1) <= (13'h1000 >> size);
    foreach (wstrb[j]) wstrb[j] == 8'hff;
  }

  // The register map is accessed a whole 64-bit register at a time: how narrower accesses
  // behave is an open question of the specification.
  constraint cfg_c {
    port == PortCfg -> {
      len == 0;
      size == 3;
      addr < CfgSpaceBytes;
      addr[2:0] == 0;
      wuser[0] == 0;
    }
  }

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_op");
  extern function string convert2string();
endclass : tagctrl_op


function tagctrl_op::new(string name = "tagctrl_op");
  super.new(name);
endfunction : new

function string tagctrl_op::convert2string();
  return $sformatf("%s %s addr 0x%016h len %0d size %0d %s", port.name(),
                   write ? "write" : "read", addr, len, size, burst.name());
endfunction : convert2string
