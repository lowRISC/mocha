// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Functional coverage of the bursts completed on the AXI port of the DUT
class axi_to_tlul_env_cov extends uvm_subscriber #(axi_mon_item);
  `uvm_component_utils(axi_to_tlul_env_cov)

  // The kinds of burst: direction, exclusive or not, burst type, length and size. The length bins
  // are a single beat, the four WRAP lengths, the other lengths up to 16 beats, and INCR bursts of
  // 17 to 128 beats and of more than 128. A burst of more than 128 beats of 8 bytes takes more than
  // 256 beats on the 32-bit side of the DUT. Each size with each length, and instr_type_i, count
  // only the bursts that the converter supports, since the others take no TL-UL access.
  covergroup burst_cg with function sample(bit write, bit lock, logic [AxiBurstWidth-1:0] burst,
                                           logic [AxiLenWidth-1:0] len,
                                           logic [AxiSizeWidth-1:0] size, bit supported,
                                           prim_mubi_pkg::mubi4_t instr_type);
    write_cp: coverpoint write;
    lock_cp: coverpoint lock;
    burst_cp: coverpoint burst {
      bins fixed = {BurstFixed};
      bins incr  = {BurstIncr};
      bins wrap  = {BurstWrap};
    }
    len_cp: coverpoint len {
      bins one     = {0};
      bins two     = {1};
      bins four    = {3};
      bins eight   = {7};
      bins sixteen = {15};
      bins other   = {2, [4:6], [8:14]};
      bins mid     = {[16:127]};
      bins long    = {[128:255]};
    }
    size_cp: coverpoint size {
      bins sizes[] = {[0:3]};
    }
    instr_type_cp: coverpoint instr_type iff (supported) {
      bins mubi4_true  = {prim_mubi_pkg::MuBi4True};
      bins mubi4_false = {prim_mubi_pkg::MuBi4False};
    }
    write_lock_cross: cross write_cp, lock_cp;
    write_burst_size_cross: cross write_cp, burst_cp, size_cp;
    burst_len_cross: cross burst_cp, len_cp {
      ignore_bins wrap_lengths = binsof(burst_cp.wrap) &&
                                 binsof(len_cp) intersect {0, 2, [4:6], [8:14], [16:255]};
      ignore_bins fixed_lengths = binsof(burst_cp.fixed) && binsof(len_cp) intersect {[16:255]};
    }
    size_len_cross: cross size_cp, len_cp iff (supported);
  endgroup : burst_cg

  // The write strobes of each beat on the bytes it carries, in the bursts that the converter
  // supports: all, some or none of them set
  covergroup wstrb_cg with function sample(logic [AxiSizeWidth-1:0] size, int unsigned num_set,
                                           int unsigned num_bytes);
    size_cp: coverpoint size {
      bins sizes[] = {[0:3]};
    }
    strobes_cp: coverpoint num_set {
      bins none = {0};
      bins some = {[1:7]} iff (num_set < num_bytes);
      bins all  = {[1:8]} iff (num_set == num_bytes);
    }
    size_strobes_cross: cross size_cp, strobes_cp {
      ignore_bins single_byte = binsof(size_cp) intersect {0} && binsof(strobes_cp.some);
    }
  endgroup : wstrb_cg

  // Set by the environment before build_phase
  axi_to_tlul_env_cfg cfg;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void write(axi_mon_item t);
endclass : axi_to_tlul_env_cov


function axi_to_tlul_env_cov::new(string name, uvm_component parent);
  super.new(name, parent);
  burst_cg = new();
  wstrb_cg = new();
endfunction : new

function void axi_to_tlul_env_cov::write(axi_mon_item t);
  axi_mon_write_item     witem;
  axi_mon_read_item      ritem;
  prim_mubi_pkg::mubi4_t instr_type = prim_mubi_pkg::mubi4_t'(cfg.instr_type_vif.sample());

  if ($cast(witem, t)) begin
    bit supported = is_supported_burst(burst_e'(witem.m_awburst), witem.m_awlen);

    burst_cg.sample(1'b1, witem.m_awlock, witem.m_awburst, witem.m_awlen, witem.m_awsize,
                    supported, instr_type);
    if (!supported) begin
      return;
    end
    foreach (witem.m_wstrb[n]) begin
      addr_t       beat_addr;
      int unsigned lower, upper;
      int unsigned num_set = 0;

      axi_beat_lanes(witem.m_awaddr, witem.m_awsize, witem.m_awlen, witem.m_awburst,
                     cfg.m_bus_bytes, n, beat_addr, lower, upper);
      for (int unsigned lane = lower; lane <= upper; lane++) begin
        num_set += witem.m_wstrb[n][lane];
      end
      wstrb_cg.sample(witem.m_awsize, num_set, upper - lower + 1);
    end
  end else if ($cast(ritem, t)) begin
    burst_cg.sample(1'b0, ritem.m_arlock, ritem.m_arburst, ritem.m_arlen, ritem.m_arsize,
                    is_supported_burst(burst_e'(ritem.m_arburst), ritem.m_arlen), instr_type);
  end
endfunction : write
