// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// An access to the tagged subordinate
class tagctrl_tag_exp extends tagctrl_exp;
  `uvm_object_utils(tagctrl_tag_exp)

  typedef struct {
    // Whether a read may return the tag set, and whether it must when the chunk is read whole
    bit may_be_set;
    bit set_if_whole;
    // Whether the chunk was written while Serving in the covered region, so that reading it
    // whole completes a round trip
    bit roundtrip;
  } chunk_exp_t;

  axi_addr_t addr;

  // Reads, per beat: the aligned address of the beat, its byte lanes, the expected bytes, and
  // which lanes are predicted
  bit [63:0]   beat_base[];
  int unsigned lower[];
  int unsigned upper[];
  bit [63:0]   data[];
  bit [7:0]    known[];

  // Reads, per chunk touched, by address / ChunkBytes; a chunk absent is not checked
  chunk_exp_t chunks[bit [63:0]];

  // What the last compare of a read saw: the tag of each round-trip chunk read whole, and the
  // number of chunks the read touched
  bit          roundtrip_tags[bit [63:0]];
  int unsigned n_chunks;

  // Standard SV/UVM methods
  extern function new(string name = "tagctrl_tag_exp");

  // Class specific methods
  extern function void compare(axi_mon_item item, ref string errors[$]);

  // tag_controller.adoc:108-109, 127-134: an access outside the tag table is forwarded, so it
  // answers OKAY
  extern local function bit check_resp(string what, logic [1:0] resp, ref string errors[$]);

  // A chunk's tag is read from the RUSER of the beats that carry its bytes: set if any of them is
  // set, which the specification does not settle. A set tag is only required of a chunk read
  // whole, since the specification does not say what RUSER carries for part of a chunk.
  extern local function void compare_read(axi_mon_read_item rd, ref string errors[$]);
endclass : tagctrl_tag_exp


function tagctrl_tag_exp::new(string name = "tagctrl_tag_exp");
  super.new(name);
endfunction : new

function void tagctrl_tag_exp::compare(axi_mon_item item, ref string errors[$]);
  axi_mon_write_item wr;
  axi_mon_read_item  rd;

  n_bytes_checked      = 0;
  n_clear_tags_checked = 0;
  n_set_tags_checked   = 0;
  roundtrip_tags.delete();
  n_chunks             = 0;
  if ($cast(wr, item)) begin
    void'(check_resp("write", wr.m_bresp, errors));
    return;
  end
  void'($cast(rd, item));
  compare_read(rd, errors);
endfunction : compare

function bit tagctrl_tag_exp::check_resp(string what, logic [1:0] resp, ref string errors[$]);
  if (resp !== RespOkay) begin
    errors.push_back($sformatf("%s at 0x%0h answered %0d, expected OKAY", what, addr, resp));
  end
  return resp === RespOkay;
endfunction : check_resp

function void tagctrl_tag_exp::compare_read(axi_mon_read_item rd, ref string errors[$]);
  int unsigned chunk_bytes[bit [63:0]];
  bit          seen_set[bit [63:0]];

  foreach (rd.m_rdata[n]) begin
    logic user = rd.m_ruser[n][0];
    if (!check_resp($sformatf("read beat %0d", n), rd.m_rresp[n], errors)) begin
      continue;
    end
    if (n >= beat_base.size()) begin
      continue;
    end
    for (int unsigned lane = lower[n]; lane <= upper[n]; lane++) begin
      bit [63:0]  a     = beat_base[n] + lane;
      bit [63:0]  chunk = a / ChunkBytes;
      logic [7:0] got   = rd.m_rdata[n][8*lane +: 8];
      if (known[n][lane]) begin
        n_bytes_checked++;
        if (got !== data[n][8*lane +: 8]) begin
          errors.push_back($sformatf("read of 0x%0h returned 0x%02h at 0x%0h, expected 0x%02h",
                                     addr, got, a, data[n][8*lane +: 8]));
        end
      end
      if (!chunk_bytes.exists(chunk)) begin
        chunk_bytes[chunk] = 0;
        seen_set[chunk]    = 1'b0;
      end
      chunk_bytes[chunk]++;
      if (user !== 1'b0) begin
        seen_set[chunk] = 1'b1;
      end
    end
  end

  n_chunks = chunk_bytes.size();
  foreach (chunk_bytes[c]) begin
    bit must_be_set;
    if (!chunks.exists(c)) begin
      continue;
    end
    must_be_set = chunks[c].set_if_whole && chunk_bytes[c] >= ChunkBytes;
    if (chunks[c].roundtrip && chunk_bytes[c] >= ChunkBytes) begin
      roundtrip_tags[c] = seen_set[c];
    end
    if (!chunks[c].may_be_set) begin
      n_clear_tags_checked++;
    end
    if (must_be_set) begin
      n_set_tags_checked++;
    end
    if (seen_set[c] && !chunks[c].may_be_set) begin
      errors.push_back($sformatf("read of 0x%0h returned a set tag for chunk 0x%0h", addr,
                                 c * ChunkBytes));
    end
    if (!seen_set[c] && must_be_set) begin
      errors.push_back($sformatf("read of 0x%0h returned a clear tag for chunk 0x%0h", addr,
                                 c * ChunkBytes));
    end
  end
endfunction : compare_read
