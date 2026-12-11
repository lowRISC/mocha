// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Reference model of the converter, from its specification in doc/ref/arch.md, AMBA AXI H.c and
// TL-UL. Take each burst completed on the AXI port of the DUT and publish the TL-UL accesses that
// carry its bytes.
//
// - Each beat carries the bytes that the burst equations of A3.4.1 give it.
// - Each 32-bit TL-UL word that holds some of those bytes takes one access, in the order of the
//   bytes in the burst. A 64-bit beat therefore takes two accesses, and a beat of 4 bytes or less
//   takes one.
// - A read reads the word. A write writes the bytes whose WSTRB is set (A3.4.4) with their data,
//   and a word with no byte to write may take a write with an empty mask, or no access.
// - Every access carries the instr_type_i of the DUT in a_user.
// - A WRAP burst, or a FIXED burst of more than one beat, takes no access: the converter does not
//   support them and answers SLVERR.
class axi_to_tlul_predictor extends uvm_component;
  `uvm_component_utils(axi_to_tlul_predictor)

  // Set by the environment before build_phase
  axi_to_tlul_env_cfg cfg;

  // Bursts completed on the AXI port of the DUT
  uvm_analysis_imp #(axi_mon_item, axi_to_tlul_predictor) m_axi_imp;

  // One expectation per burst
  uvm_analysis_port #(axi_to_tlul_exp_item) m_exp_port;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);

  // Class specific methods
  // Publish the expectation for a burst completed on the AXI port of the DUT
  extern function void write(axi_mon_item item);

  // Add the accesses that carry the bytes of beat n to exp
  //
  //    witem: The burst if it is a write, null for a read
  extern local function void predict_beat(axi_to_tlul_exp_item exp, addr_t addr, int unsigned n,
                                          axi_mon_write_item witem);
endclass : axi_to_tlul_predictor


function axi_to_tlul_predictor::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_to_tlul_predictor::build_phase(uvm_phase phase);
  m_axi_imp  = new("m_axi_imp", this);
  m_exp_port = new("m_exp_port", this);
endfunction : build_phase

function void axi_to_tlul_predictor::write(axi_mon_item item);
  axi_to_tlul_exp_item exp = axi_to_tlul_exp_item::type_id::create("exp");
  axi_mon_write_item   witem;
  axi_mon_read_item    ritem;
  addr_t               addr;

  exp.m_burst      = item;
  exp.m_instr_type = prim_mubi_pkg::mubi4_t'(cfg.instr_type_vif.sample());
  if ($cast(witem, item)) begin
    exp.m_write      = 1'b1;
    exp.m_lock       = witem.m_awlock;
    exp.m_burst_type = burst_e'(witem.m_awburst);
    exp.m_len        = witem.m_awlen;
    exp.m_size       = witem.m_awsize;
    addr             = witem.m_awaddr;
  end else if ($cast(ritem, item)) begin
    exp.m_lock       = ritem.m_arlock;
    exp.m_burst_type = burst_e'(ritem.m_arburst);
    exp.m_len        = ritem.m_arlen;
    exp.m_size       = ritem.m_arsize;
    addr             = ritem.m_araddr;
  end

  exp.m_unsupported = (exp.m_burst_type == BurstWrap) ||
                      ((exp.m_burst_type == BurstFixed) && (exp.m_len > 0));
  if (!exp.m_unsupported) begin
    for (int unsigned n = 0; n <= exp.m_len; n++) begin
      predict_beat(exp, addr, n, witem);
    end
  end
  m_exp_port.write(exp);
endfunction : write

function void axi_to_tlul_predictor::predict_beat(axi_to_tlul_exp_item exp, addr_t addr,
                                                  int unsigned n, axi_mon_write_item witem);
  addr_t       beat_addr;
  int unsigned lower, upper;

  axi_beat_lanes(addr, exp.m_size, exp.m_len, exp.m_burst_type, cfg.m_bus_bytes, n, beat_addr,
                 lower, upper);
  for (int unsigned lane = lower; lane <= upper; lane++) begin
    addr_t       byte_addr = beat_addr - (beat_addr % cfg.m_bus_bytes) + lane;
    addr_t       word_addr = byte_addr - (byte_addr % TlWordBytes);
    int unsigned b         = byte_addr % TlWordBytes;
    int unsigned last      = exp.m_accesses.size() - 1;

    // The first byte of the beat in a word opens the access to that word
    if ((exp.m_accesses.size() == 0) || (exp.m_accesses[last].beat != n) ||
        (exp.m_accesses[last].word_addr != word_addr)) begin
      exp.m_accesses.push_back('{beat: n, word_addr: word_addr, default: '0});
      last = exp.m_accesses.size() - 1;
    end
    exp.m_accesses[last].lanes[b] = 1'b1;
    if ((witem != null) && witem.m_wstrb[n][lane]) begin
      exp.m_accesses[last].mask[b] = 1'b1;
      exp.m_accesses[last].data[8 * b +: 8] = witem.m_wdata[n][8 * lane +: 8];
    end
  end
endfunction : predict_beat
