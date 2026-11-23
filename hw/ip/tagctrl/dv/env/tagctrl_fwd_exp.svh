// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The request on the untagged manager that a tagged access is forwarded as: the same request
// without user fields (tag_controller.adoc:212-213). A read returns on the tagged subordinate
// the data and responses the forwarded read fetched (tag_controller.adoc:176-179).
class tagctrl_fwd_exp extends tagctrl_exp;
  `uvm_object_utils(tagctrl_fwd_exp)

  // The tagged access
  axi_mon_item tag_item;

  local string what;

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_fwd_exp");

  // Class specific methods
  extern function void compare(axi_mon_item item, ref string errors[$]);
  extern local function void field(string name, logic [63:0] got, logic [63:0] exp,
                                   ref string errors[$]);
endclass : tagctrl_fwd_exp


function tagctrl_fwd_exp::new(string name = "tagctrl_fwd_exp");
  super.new(name);
endfunction : new

function void tagctrl_fwd_exp::compare(axi_mon_item item, ref string errors[$]);
  axi_mon_write_item twr, wr;
  axi_mon_read_item  trd, rd;

  what = $sformatf("forward of the tagged access at 0x%0h", tag_item.get_addr());
  if ($cast(twr, tag_item)) begin
    if (!$cast(wr, item)) begin
      errors.push_back($sformatf("%s is a read of 0x%0h", what, item.get_addr()));
      return;
    end
    field("AWADDR", wr.m_awaddr, twr.m_awaddr, errors);
    field("AWLEN", wr.m_awlen, twr.m_awlen, errors);
    field("AWSIZE", wr.m_awsize, twr.m_awsize, errors);
    field("AWBURST", wr.m_awburst, twr.m_awburst, errors);
    field("AWLOCK", wr.m_awlock, twr.m_awlock, errors);
    field("AWCACHE", wr.m_awcache, twr.m_awcache, errors);
    field("AWPROT", wr.m_awprot, twr.m_awprot, errors);
    field("AWQOS", wr.m_awqos, twr.m_awqos, errors);
    field("AWREGION", wr.m_awregion, twr.m_awregion, errors);
    if (wr.m_wdata.size() != twr.m_wdata.size()) begin
      errors.push_back($sformatf("%s has %0d beats, expected %0d", what, wr.m_wdata.size(),
                                 twr.m_wdata.size()));
      return;
    end
    foreach (twr.m_wdata[n]) begin
      field($sformatf("beat %0d WSTRB", n), wr.m_wstrb[n][BusBytes-1:0],
            twr.m_wstrb[n][BusBytes-1:0], errors);
      for (int unsigned lane = 0; lane < BusBytes; lane++) begin
        if (twr.m_wstrb[n][lane] !== 1'b1) begin
          continue;
        end
        field($sformatf("beat %0d byte %0d", n, lane), wr.m_wdata[n][8*lane +: 8],
              twr.m_wdata[n][8*lane +: 8], errors);
      end
    end
    return;
  end

  void'($cast(trd, tag_item));
  if (!$cast(rd, item)) begin
    errors.push_back($sformatf("%s is a write of 0x%0h", what, item.get_addr()));
    return;
  end
  field("ARADDR", rd.m_araddr, trd.m_araddr, errors);
  field("ARLEN", rd.m_arlen, trd.m_arlen, errors);
  field("ARSIZE", rd.m_arsize, trd.m_arsize, errors);
  field("ARBURST", rd.m_arburst, trd.m_arburst, errors);
  field("ARLOCK", rd.m_arlock, trd.m_arlock, errors);
  field("ARCACHE", rd.m_arcache, trd.m_arcache, errors);
  field("ARPROT", rd.m_arprot, trd.m_arprot, errors);
  field("ARQOS", rd.m_arqos, trd.m_arqos, errors);
  field("ARREGION", rd.m_arregion, trd.m_arregion, errors);
  if (rd.m_rdata.size() != trd.m_rdata.size()) begin
    errors.push_back($sformatf("%s has %0d beats, expected %0d", what, rd.m_rdata.size(),
                               trd.m_rdata.size()));
    return;
  end
  // The tagged read is the expected side here: it must return what memory returned
  foreach (trd.m_rdata[n]) begin
    bit [63:0]   beat_addr;
    int unsigned lower, upper;
    axi_beat_lanes(trd.m_araddr, trd.m_arsize, trd.m_arlen, trd.m_arburst, BusBytes, n,
                   beat_addr, lower, upper);
    field($sformatf("tagged beat %0d RRESP", n), trd.m_rresp[n], rd.m_rresp[n], errors);
    for (int unsigned lane = lower; lane <= upper; lane++) begin
      field($sformatf("tagged beat %0d byte %0d", n, lane), trd.m_rdata[n][8*lane +: 8],
            rd.m_rdata[n][8*lane +: 8], errors);
    end
  end
endfunction : compare

function void tagctrl_fwd_exp::field(string name, logic [63:0] got, logic [63:0] exp,
                                     ref string errors[$]);
  if (got !== exp) begin
    errors.push_back($sformatf("%s: %s 0x%0h, expected 0x%0h", what, name, got, exp));
  end
endfunction : field
