// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Assertions for axi_sram, bound into every axi_sram instance. They cover the verification plan's
// assertion items; the DUT's own output-known checks live in the RTL.

`include "prim_assert.sv"

module axi_sram_assert (
  input logic                           clk_i,
  input logic                           rst_ni,

  // The DUT's AXI device port.
  input top_pkg::axi_dev_req_t          axi_req_i,
  input top_pkg::axi_dev_resp_t         axi_resp_o,

  // The DUT's memory-side request, for the tag write path.
  input logic                           sram_req,
  input logic                           sram_we_d,
  input logic [top_pkg::AxiDataWidth/8-1:0]
                                        sram_be,
  input logic                           sram_cheri_w_tag_masked
);

  // The tag layout assumes an 8-byte bus word and a 16-byte capability, so two words per tag bit.
  `ASSERT_INIT(GeometryMatchesSpec_A,
               top_pkg::AxiDataWidth == 64 && top_pkg::CapSizeBits == 128)

  // The address map must reserve the 128 KiB the SRAM is specified to hold.
  `ASSERT_INIT(SramSizeMatchesSpec_A, top_pkg::SRAMLength == 128 * 1024)

  // A partially strobed write cannot carry a capability, so it must not set the tag (A3.4.4).
  `ASSERT(TagSetNeedsFullStrobe_A,
          sram_req && sram_we_d && sram_cheri_w_tag_masked |-> sram_be == '1,
          clk_i, !rst_ni)

  // Last byte address of an INCR burst, from its aligned start (A4.1.3).
  function automatic logic [top_pkg::AxiAddrWidth-1:0] incr_burst_last_byte(
      logic [top_pkg::AxiAddrWidth-1:0] addr,
      logic [                      7:0] len,
      logic [                      2:0] size);
    logic [top_pkg::AxiAddrWidth-1:0] beat_bytes = top_pkg::AxiAddrWidth'(1) << size;
    logic [top_pkg::AxiAddrWidth-1:0] aligned    = addr & ~(beat_bytes - 1);
    return aligned + ((top_pkg::AxiAddrWidth'(len) + 1) << size) - 1;
  endfunction

  // A burst must not cross a 4KB boundary (A4.1.2). The SRAM is one contiguous mapped region, so a
  // crossing burst would also take its later beats outside the range the map gives it. Only INCR
  // is checked: a FIXED burst reuses one address and a WRAP burst stays inside its aligned block.
  `ASSERT(AwNo4kbCrossing_A,
          axi_req_i.aw_valid && axi_resp_o.aw_ready && axi_req_i.aw.burst == 2'b01 |->
          (axi_req_i.aw.addr >> 12) ==
          (incr_burst_last_byte(axi_req_i.aw.addr, axi_req_i.aw.len, axi_req_i.aw.size) >> 12),
          clk_i, !rst_ni)

  `ASSERT(ArNo4kbCrossing_A,
          axi_req_i.ar_valid && axi_resp_o.ar_ready && axi_req_i.ar.burst == 2'b01 |->
          (axi_req_i.ar.addr >> 12) ==
          (incr_burst_last_byte(axi_req_i.ar.addr, axi_req_i.ar.len, axi_req_i.ar.size) >> 12),
          clk_i, !rst_ni)

  // A request is answered within a bounded window, measured from where the memory has all it
  // needs -- the last write beat, or the read request -- so the bound does not depend on how the
  // manager paces the channels. Later beats of a read burst are paced by RREADY, so only the first
  // is bounded.
  localparam int unsigned RespMaxCycles = 32;

  // After reset the SRAM clears every tag before it serves requests, one 64-bit tag word per
  // cycle. A request made meanwhile is bounded from the end of that window instead.
  localparam int unsigned TagInitCycles =
      top_pkg::SRAMLength / (top_pkg::CapSizeBits / 8) / top_pkg::AxiDataWidth;

  int unsigned init_cycles;
  logic        init_done;

  assign init_done = init_cycles == TagInitCycles;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      init_cycles <= 0;
    end else if (!init_done) begin
      init_cycles <= init_cycles + 1;
    end
  end

  // Write bursts whose last beat has been accepted and whose B has not. While one is owed, BVALID
  // may not stay low for longer than the bound, so a B held by BREADY cannot stand in for the one
  // owed to a later burst.
  int unsigned b_owed;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      b_owed <= 0;
    end else begin
      b_owed <= b_owed + (axi_req_i.w_valid && axi_resp_o.w_ready && axi_req_i.w.last)
                       - (axi_resp_o.b_valid && axi_req_i.b_ready);
    end
  end

  `ASSERT(BValidBounded_A,
          b_owed != 0 && init_done |-> ##[0:RespMaxCycles] axi_resp_o.b_valid,
          clk_i, !rst_ni)

  // A read burst accepted and not yet answered with its first beat. The memory accepts one read
  // burst at a time.
  logic r_owed;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      r_owed <= 1'b0;
    end else if (axi_req_i.ar_valid && axi_resp_o.ar_ready) begin
      r_owed <= 1'b1;
    end else if (axi_resp_o.r_valid) begin
      r_owed <= 1'b0;
    end
  end

  `ASSERT(RValidBounded_A,
          r_owed && init_done |-> ##[0:RespMaxCycles] axi_resp_o.r_valid,
          clk_i, !rst_ni)

  // Track the read burst in flight. The memory answers reads in request order and never
  // interleaves beats of different bursts, so one burst's beats always arrive together.
  logic        r_beat;              // an R beat is accepted this cycle
  logic        tag_write;           // the tag memory is written this cycle
  logic        r_in_burst;          // a burst is open: its first beat went out, its last has not
  logic        r_first_user;        // RUSER of the open burst's first beat
  int unsigned r_beat_count;        // beats of the open burst accepted so far
  logic        r_tag_write_seen;    // a tag write landed since the open burst's first beat

  assign r_beat    = axi_resp_o.r_valid && axi_req_i.r_ready;
  assign tag_write = sram_req && sram_we_d;

  // Attributes of the AR governing the beats on the bus. The memory accepts one read burst at a
  // time, so a single set of registers tracks it.
  logic [top_pkg::AxiAddrWidth-1:0] ar_addr_q;
  logic [                      7:0] ar_len_q;
  logic [                      2:0] ar_size_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      ar_addr_q <= '0;
      ar_len_q  <= '0;
      ar_size_q <= '0;
    end else if (axi_req_i.ar_valid && axi_resp_o.ar_ready) begin
      ar_addr_q <= axi_req_i.ar.addr;
      ar_len_q  <= axi_req_i.ar.len;
      ar_size_q <= axi_req_i.ar.size;
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      r_in_burst       <= 1'b0;
      r_first_user     <= 1'b0;
      r_beat_count     <= 0;
      r_tag_write_seen <= 1'b0;
    end else if (r_beat) begin
      r_in_burst <= !axi_resp_o.r.last;
      if (!r_in_burst) begin
        r_first_user     <= axi_resp_o.r.user[0];
        r_beat_count     <= 1;
        r_tag_write_seen <= tag_write;
      end else begin
        r_beat_count     <= r_beat_count + 1;
        r_tag_write_seen <= r_tag_write_seen | tag_write;
      end
    end else if (r_in_burst) begin
      r_tag_write_seen <= r_tag_write_seen | tag_write;
    end
  end

  // A beat may carry a tag only when the burst reads both 8-byte halves of the beat's 16-byte slot
  // in full. A read that covers only part of a capability must come back untagged.
  logic [top_pkg::AxiAddrWidth-1:0] r_first_word;  // first 8-byte word the burst reads in full
  logic [top_pkg::AxiAddrWidth-1:0] r_last_word;   // last 8-byte word the burst reads
  logic [top_pkg::AxiAddrWidth-1:0] r_beat_word;   // word of the beat on the bus
  logic [top_pkg::AxiAddrWidth-1:0] r_other_half;  // the other half of that beat's slot
  logic                             r_whole_slot;

  assign r_first_word = (ar_addr_q + 7) & ~top_pkg::AxiAddrWidth'(7);
  assign r_last_word  = (ar_addr_q & ~top_pkg::AxiAddrWidth'(7)) +
                        (top_pkg::AxiAddrWidth'(ar_len_q) << 3);
  assign r_beat_word  = (ar_addr_q & ~top_pkg::AxiAddrWidth'(7)) +
                        (top_pkg::AxiAddrWidth'(r_in_burst ? r_beat_count : 0) << 3);
  assign r_other_half = r_beat_word ^ top_pkg::AxiAddrWidth'(8);
  assign r_whole_slot = ar_size_q == 3'd3 &&
                        r_beat_word  >= r_first_word && r_beat_word  <= r_last_word &&
                        r_other_half >= r_first_word && r_other_half <= r_last_word;

  `ASSERT(NonCapReadHasNoTag_A,
          r_beat && !r_whole_slot |-> axi_resp_o.r.user[0] == 1'b0,
          clk_i, !rst_ni)

  // A capability read is a two-beat burst and its region owns a single tag bit, so both beats
  // return the same value. Excluded is a tag write landing inside the burst, which the manager has
  // not ordered against the read: the beats are separate memory accesses, so either may see it.
  `ASSERT(CapReadRuserBeatsAgree_A,
          r_beat && axi_resp_o.r.last && r_in_burst && r_beat_count == 1 &&
          !(r_tag_write_seen || tag_write) |-> axi_resp_o.r.user[0] == r_first_user,
          clk_i, !rst_ni)

endmodule
