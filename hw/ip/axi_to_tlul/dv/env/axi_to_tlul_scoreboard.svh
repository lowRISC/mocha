// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`uvm_analysis_imp_decl(_exp)
`uvm_analysis_imp_decl(_tl_a)
`uvm_analysis_imp_decl(_tl_d)

// Check each burst completed on the AXI port of the DUT against the expectation of the predictor
// and the TL-UL accesses completed since the previous burst. Those are the accesses of this burst,
// since the testbench sends one burst at a time. The rules come from the converter specification
// in doc/ref/arch.md:
// - The accesses are the expected ones, in order, and there is none beyond them.
// - Each access has a_size 2 and the address of its word. A read is a Get with every bit of a_mask
//   set. A write has the strobes of the word in a_mask, their bytes in a_data, and is a PutFullData
//   when all four strobes are set, a PutPartialData otherwise.
// - a_user carries the expected instr_type, and the command and data integrity of tlul_pkg.
// - Every access completed before the burst did, since the converter answers only then, and no
//   request comes or is left after the last burst.
// - A write has one W beat, and a read one R beat, per beat of the burst.
// - BRESP is SLVERR if the converter does not support the burst or an access of the burst returned
//   d_error, and OKAY otherwise. RRESP is the same for the accesses of each beat.
// - The R data of a beat that returns OKAY is the d_data of its accesses, on its byte lanes.
class axi_to_tlul_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(axi_to_tlul_scoreboard)

  // Set by the environment before build_phase
  axi_to_tlul_env_cfg cfg;

  // Expectations from the predictor, one per burst
  uvm_analysis_imp_exp #(axi_to_tlul_exp_item, axi_to_tlul_scoreboard) m_exp_imp;

  // Requests accepted and accesses completed on the TL-UL port of the DUT
  uvm_analysis_imp_tl_a #(tl_seq_item, axi_to_tlul_scoreboard) m_tl_a_imp;
  uvm_analysis_imp_tl_d #(tl_seq_item, axi_to_tlul_scoreboard) m_tl_d_imp;

  // TL-UL accesses completed since the last burst checked, oldest first
  local tl_seq_item m_tl_done[$];

  // The number of TL-UL requests accepted with no response yet
  local int unsigned m_num_tl_pending;

  // The number of bursts checked
  local int unsigned m_num_checked;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void check_phase(uvm_phase phase);

  // Class specific methods
  // Check a completed burst and the TL-UL accesses made for it
  extern function void write_exp(axi_to_tlul_exp_item exp);

  // Count a request accepted on the TL-UL port of the DUT
  extern function void write_tl_a(tl_seq_item item);

  // Take an access completed on the TL-UL port of the DUT
  extern function void write_tl_d(tl_seq_item item);

  // Return whether item writes nothing to the word at word_addr
  extern local function bit is_empty_write(tl_seq_item item, addr_t word_addr);

  // Check a TL-UL access against the access that the predictor expects
  //
  //    exp:  The expectation of the burst
  //    idx:  The index of the expected access in exp.m_accesses
  //    item: The completed TL-UL access
  extern local function void check_access(axi_to_tlul_exp_item exp, int unsigned idx,
                                          tl_seq_item item);

  // Check the B or R responses of the burst against the TL-UL accesses made for it
  //
  //    exp:   The expectation of the burst
  //    items: For each access of exp.m_accesses, the TL-UL access that carried it, or null if none
  //           did
  extern local function void check_response(axi_to_tlul_exp_item exp,
                                            const ref tl_seq_item items[$]);
endclass : axi_to_tlul_scoreboard


function axi_to_tlul_scoreboard::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_to_tlul_scoreboard::build_phase(uvm_phase phase);
  m_exp_imp  = new("m_exp_imp", this);
  m_tl_a_imp = new("m_tl_a_imp", this);
  m_tl_d_imp = new("m_tl_d_imp", this);
endfunction : build_phase

function void axi_to_tlul_scoreboard::check_phase(uvm_phase phase);
  if ((m_tl_done.size() > 0) || (m_num_tl_pending > 0)) begin
    `uvm_error("tl_access", $sformatf({"%0d TL-UL accesses completed and %0d still waiting for ",
                                       "their response after the last burst"},
                                      m_tl_done.size(), m_num_tl_pending))
  end
  // The TL-UL monitor publishes a request only once it is accepted
  if (cfg.m_tl_agent_cfg.vif.h2d.a_valid) begin
    `uvm_error("tl_access", "A TL-UL request is waiting for a_ready after the last burst")
  end
  if (m_num_checked != cfg.m_num_bursts) begin
    `uvm_error("burst", $sformatf("Checked %0d bursts, the test sent %0d", m_num_checked,
                                  cfg.m_num_bursts))
  end
endfunction : check_phase

function void axi_to_tlul_scoreboard::write_exp(axi_to_tlul_exp_item exp);
  tl_seq_item  done[$] = m_tl_done;
  tl_seq_item  items[$];
  int unsigned next = 0;

  m_tl_done.delete();
  if (m_num_tl_pending > 0) begin
    `uvm_error("tl_access", $sformatf("%0s completed with %0d TL-UL accesses still waiting",
                                      exp.convert2string(), m_num_tl_pending))
  end

  foreach (exp.m_accesses[i]) begin
    // A word with no byte to write may take no access
    if (exp.m_write && (exp.m_accesses[i].mask == '0) &&
        !((next < done.size()) && is_empty_write(done[next], exp.m_accesses[i].word_addr))) begin
      items.push_back(null);
      continue;
    end
    if (next >= done.size()) begin
      `uvm_error("tl_access", $sformatf("%0s: no TL-UL access for beat %0d at 0x%0h",
                                        exp.convert2string(), exp.m_accesses[i].beat,
                                        exp.m_accesses[i].word_addr))
      items.push_back(null);
      continue;
    end
    check_access(exp, i, done[next]);
    items.push_back(done[next]);
    next++;
  end
  if (next < done.size()) begin
    tlul_pkg::tl_a_op_e opcode = tlul_pkg::tl_a_op_e'(done[next].a_opcode);

    `uvm_error("tl_access", $sformatf("%0s: %0d TL-UL accesses beyond its bytes, from %0s at 0x%0h",
                                      exp.convert2string(), done.size() - next, opcode.name(),
                                      done[next].a_addr))
  end

  check_response(exp, items);
  m_num_checked++;
endfunction : write_exp

function void axi_to_tlul_scoreboard::write_tl_a(tl_seq_item item);
  // The TL-UL device stops after the last burst, so a request then would only end in a timeout
  if (m_num_checked == cfg.m_num_bursts) begin
    `uvm_error("tl_access", {"TL-UL request after the last burst: ", item.convert2string()})
  end
  m_num_tl_pending++;
endfunction : write_tl_a

function void axi_to_tlul_scoreboard::write_tl_d(tl_seq_item item);
  if (m_num_tl_pending == 0) begin
    `uvm_fatal("tl_access", {"TL-UL response with no request: ", item.convert2string()})
  end
  m_num_tl_pending--;
  m_tl_done.push_back(item);
endfunction : write_tl_d

function bit axi_to_tlul_scoreboard::is_empty_write(tl_seq_item item, addr_t word_addr);
  return (item.a_opcode == tlul_pkg::PutPartialData) && (item.a_mask == '0) &&
         (item.a_addr == word_addr);
endfunction : is_empty_write

function void axi_to_tlul_scoreboard::check_access(axi_to_tlul_exp_item exp, int unsigned idx,
                                                   tl_seq_item item);
  axi_to_tlul_access_t  acc  = exp.m_accesses[idx];
  tlul_pkg::tl_a_user_t user = tlul_pkg::tl_a_user_t'(item.a_user);
  tlul_pkg::tl_h2d_t    h2d  = tlul_pkg::TL_H2D_DEFAULT;
  tlul_pkg::tl_a_op_e   opcode;
  bit [TlWordBytes-1:0] mask;
  string                what = $sformatf("%0s, TL-UL access %0d", exp.convert2string(), idx);

  if (exp.m_write) begin
    mask   = acc.mask;
    opcode = (acc.mask == '1) ? tlul_pkg::PutFullData : tlul_pkg::PutPartialData;
  end else begin
    mask   = '1;
    opcode = tlul_pkg::Get;
  end
  if ((item.a_addr != acc.word_addr) || (item.a_size != 2)) begin
    `uvm_error("tl_access", $sformatf("%0s: a_address 0x%0h and a_size %0d, expected 0x%0h and 2",
                                      what, item.a_addr, item.a_size, acc.word_addr))
  end
  if ((item.a_opcode != opcode) || (item.a_mask != mask)) begin
    `uvm_error("tl_access", $sformatf("%0s: a_opcode %0d and a_mask 0x%0h, expected %0s and 0x%0h",
                                      what, item.a_opcode, item.a_mask, opcode.name(), mask))
  end
  for (int unsigned b = 0; b < TlWordBytes; b++) begin
    if (exp.m_write && acc.mask[b] && (item.a_data[8 * b +: 8] != acc.data[8 * b +: 8])) begin
      `uvm_error("tl_access", $sformatf("%0s: a_data 0x%0h, expected 0x%0h on a_mask 0x%0h",
                                        what, item.a_data, acc.data, acc.mask))
      break;
    end
  end

  if (user.instr_type != exp.m_instr_type) begin
    `uvm_error("tl_access", $sformatf("%0s: instr_type 0x%0h, expected 0x%0h", what,
                                      user.instr_type, exp.m_instr_type))
  end
  h2d.a_address         = item.a_addr;
  h2d.a_opcode          = tlul_pkg::tl_a_op_e'(item.a_opcode);
  h2d.a_mask            = item.a_mask;
  h2d.a_user.instr_type = user.instr_type;
  if (user.cmd_intg != tlul_pkg::get_cmd_intg(h2d)) begin
    `uvm_error("tl_access", $sformatf("%0s: a_user.cmd_intg 0x%0h, expected 0x%0h", what,
                                      user.cmd_intg, tlul_pkg::get_cmd_intg(h2d)))
  end
  if (user.data_intg != tlul_pkg::get_data_intg(item.a_data)) begin
    `uvm_error("tl_access", $sformatf("%0s: a_user.data_intg 0x%0h, expected 0x%0h", what,
                                      user.data_intg, tlul_pkg::get_data_intg(item.a_data)))
  end
endfunction : check_access

function void axi_to_tlul_scoreboard::check_response(axi_to_tlul_exp_item exp,
                                                     const ref tl_seq_item items[$]);
  axi_mon_write_item witem;
  axi_mon_read_item  ritem;

  if ($cast(witem, exp.m_burst)) begin
    axi_resp_e bresp = exp.m_unsupported ? RespSlverr : RespOkay;

    // The protocol assertions check WLAST on the pins. This checks that the monitor item, whose
    // beats the predictor walks, holds all of them.
    if ((witem.m_wdata.size() != exp.m_len + 1) || (witem.m_wstrb.size() != exp.m_len + 1)) begin
      `uvm_error("axi_burst", $sformatf("%0s: %0d W beats of data and %0d WSTRB",
                                        exp.convert2string(), witem.m_wdata.size(),
                                        witem.m_wstrb.size()))
    end
    foreach (items[i]) begin
      if ((items[i] != null) && items[i].d_error) begin
        bresp = RespSlverr;
      end
    end
    if (witem.m_bresp !== bresp) begin
      `uvm_error("axi_response", $sformatf("%0s: BRESP 0x%0h, expected 0x%0h",
                                           exp.convert2string(), witem.m_bresp, bresp))
    end
  end else if ($cast(ritem, exp.m_burst)) begin
    // The protocol assertions check RLAST on the pins. This checks that the monitor item, whose
    // beats the comparisons below walk, holds all of them.
    if ((ritem.m_rdata.size() != exp.m_len + 1) || (ritem.m_rresp.size() != exp.m_len + 1)) begin
      `uvm_error("axi_response", $sformatf("%0s: %0d R beats of data and %0d RRESP",
                                           exp.convert2string(), ritem.m_rdata.size(),
                                           ritem.m_rresp.size()))
    end
    foreach (ritem.m_rdata[n]) begin
      axi_resp_e                rresp = exp.m_unsupported ? RespSlverr : RespOkay;
      bit [AxiMaxDataWidth-1:0] data  = '0;
      bit [AxiMaxDataWidth-1:0] mask  = '0;

      foreach (exp.m_accesses[i]) begin
        int unsigned lane = exp.m_accesses[i].word_addr % cfg.m_bus_bytes;

        if ((exp.m_accesses[i].beat != n) || (items[i] == null)) begin
          continue;
        end
        if (items[i].d_error) begin
          rresp = RespSlverr;
        end
        for (int unsigned b = 0; b < TlWordBytes; b++) begin
          if (exp.m_accesses[i].lanes[b]) begin
            data[8 * (lane + b) +: 8] = items[i].d_data[8 * b +: 8];
            mask[8 * (lane + b) +: 8] = 8'hff;
          end
        end
      end
      if (ritem.m_rresp[n] !== rresp) begin
        `uvm_error("axi_response", $sformatf("%0s: RRESP 0x%0h on beat %0d, expected 0x%0h",
                                             exp.convert2string(), ritem.m_rresp[n], n, rresp))
      end
      if ((rresp == RespOkay) && ((ritem.m_rdata[n] & mask) !== data)) begin
        `uvm_error("axi_response", $sformatf("%0s: RDATA 0x%0h on beat %0d, expected 0x%0h",
                                             exp.convert2string(), ritem.m_rdata[n] & mask, n,
                                             data))
      end
    end
  end
endfunction : check_response
