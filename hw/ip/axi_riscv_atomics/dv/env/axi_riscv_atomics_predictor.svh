// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Reference model of the adapter for plain and exclusive accesses, from the exclusive accesses of
// AMBA AXI H.c (A7.2), which the LR/SC rules of the RISC-V A extension allow, and the PULP
// documentation. Take each access completed on the subordinate port of the DUT, keep a byte memory
// and an exclusive access monitor per ID, and publish what the access should have returned and what
// the manager port carries for it.
//
// - A plain read returns OKAY and the memory, a plain write returns OKAY and updates the memory.
// - An exclusive read (LR) returns EXOKAY and the memory. Its ID then monitors the bytes it read,
//   which replaces what the ID monitored before.
// - An exclusive write (SC) succeeds only if its ID monitors the same location with the same
//   attributes. It then returns EXOKAY and updates the memory. Otherwise it returns OKAY and leaves
//   the memory unchanged.
// - A write to monitored bytes, a successful SC included, ends the monitoring of those bytes for
//   every ID.
// - The manager port carries the same read for a read, the same write for a write that updates the
//   memory, and nothing for a failed SC.
//
// The model takes the accesses in the order they complete, which is the order they take effect
// when each access waits for the response of the previous one. A byte never written reads as the
// default byte of the subordinate agent.
class axi_riscv_atomics_predictor extends uvm_component;
  `uvm_component_utils(axi_riscv_atomics_predictor)

  // What an exclusive access monitor holds: the location of the exclusive read and the attributes
  // that its exclusive write must repeat (A7.2.4)
  typedef struct {
    addr_t                    addr;
    bit [AxiLenWidth-1:0]     len;
    bit [AxiSizeWidth-1:0]    size;
    bit [AxiBurstWidth-1:0]   burst;
    bit [AxiRegionWidth-1:0]  region;
    bit [AxiCacheWidth-1:0]   cache;
    bit [AxiProtWidth-1:0]    prot;
  } excl_t;

  // Set by the environment before build_phase
  axi_riscv_atomics_env_cfg cfg;

  // Accesses completed on the subordinate port of the DUT
  uvm_analysis_imp #(axi_mon_item, axi_riscv_atomics_predictor) m_up_txn_imp;

  // One expectation per access
  uvm_analysis_port #(axi_riscv_atomics_exp_item) m_exp_port;

  // Reference memory, one entry per written byte
  local bit [7:0] m_mem[addr_t];

  // The location that each ID monitors
  local excl_t m_monitors[id_t];

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);

  // Class specific methods
  // Publish the expectation for an access completed on the subordinate port of the DUT
  extern function void write(axi_mon_item item);

  extern local function void predict_read(axi_mon_read_item item, axi_riscv_atomics_exp_item exp);
  extern local function void predict_write(axi_mon_write_item item,
                                           axi_riscv_atomics_exp_item exp);

  // Return the byte that a read of addr returns
  extern local function bit [7:0] mem_byte(addr_t addr);

  // End the monitoring of every location that holds one of the bytes
  extern local function void clear_monitors(const ref bit [7:0] bytes[addr_t]);
endclass : axi_riscv_atomics_predictor


function axi_riscv_atomics_predictor::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_riscv_atomics_predictor::build_phase(uvm_phase phase);
  m_up_txn_imp = new("m_up_txn_imp", this);
  m_exp_port   = new("m_exp_port", this);
endfunction : build_phase

function void axi_riscv_atomics_predictor::write(axi_mon_item item);
  axi_riscv_atomics_exp_item exp = axi_riscv_atomics_exp_item::type_id::create("exp");
  axi_mon_write_item         witem;
  axi_mon_read_item          ritem;

  exp.m_id   = id_t'(item.get_id());
  exp.m_addr = addr_t'(item.get_addr());
  if ($cast(witem, item)) begin
    predict_write(witem, exp);
  end else if ($cast(ritem, item)) begin
    predict_read(ritem, exp);
  end
  m_exp_port.write(exp);
endfunction : write

function void axi_riscv_atomics_predictor::predict_read(axi_mon_read_item item,
                                                         axi_riscv_atomics_exp_item exp);
  bit exclusive = item.m_arlock;

  exp.m_kind   = exclusive ? AccessLr : AccessLoad;
  exp.m_len    = item.m_arlen;
  exp.m_size   = item.m_arsize;
  exp.m_burst  = item.m_arburst;
  exp.m_lock   = item.m_arlock;
  exp.m_cache  = item.m_arcache;
  exp.m_prot   = item.m_arprot;
  exp.m_region = item.m_arregion;
  exp.m_dn     = DnRead;
  for (int unsigned n = 0; n <= item.m_arlen; n++) begin
    addr_t                    beat_addr;
    int unsigned              lower, upper;
    bit [AxiMaxDataWidth-1:0] data  = '0;
    bit [AxiMaxStrbWidth-1:0] lanes = '0;

    axi_beat_lanes(item.m_araddr, item.m_arsize, item.m_arlen, item.m_arburst, cfg.m_bus_bytes, n,
                   beat_addr, lower, upper);
    for (int unsigned lane = lower; lane <= upper; lane++) begin
      data[8 * lane +: 8] = mem_byte(beat_addr - (beat_addr % cfg.m_bus_bytes) + lane);
      lanes[lane]         = 1'b1;
    end
    exp.m_rresp.push_back(exclusive ? RespExOkay : RespOkay);
    exp.m_rdata.push_back(data);
    exp.m_rlanes.push_back(lanes);
  end

  if (exclusive) begin
    m_monitors[exp.m_id] = excl_t'{addr:   item.m_araddr,
                                   len:    item.m_arlen,
                                   size:   item.m_arsize,
                                   burst:  item.m_arburst,
                                   region: item.m_arregion,
                                   cache:  item.m_arcache,
                                   prot:   item.m_arprot};
  end
endfunction : predict_read

function void axi_riscv_atomics_predictor::predict_write(axi_mon_write_item item,
                                                          axi_riscv_atomics_exp_item exp);
  bit       exclusive = item.m_awlock;
  bit       succeeds  = 1'b1;
  bit [7:0] bytes[addr_t];

  exp.m_kind   = exclusive ? AccessSc : AccessStore;
  exp.m_len    = item.m_awlen;
  exp.m_size   = item.m_awsize;
  exp.m_burst  = item.m_awburst;
  exp.m_lock   = item.m_awlock;
  exp.m_cache  = item.m_awcache;
  exp.m_prot   = item.m_awprot;
  exp.m_region = item.m_awregion;
  foreach (item.m_wdata[n]) begin
    addr_t       beat_addr;
    int unsigned lower, upper;

    axi_beat_lanes(item.m_awaddr, item.m_awsize, item.m_awlen, item.m_awburst, cfg.m_bus_bytes, n,
                   beat_addr, lower, upper);
    for (int unsigned lane = lower; lane <= upper; lane++) begin
      if (item.m_wstrb[n][lane]) begin
        bytes[beat_addr - (beat_addr % cfg.m_bus_bytes) + lane] = item.m_wdata[n][8 * lane +: 8];
      end
    end
  end

  if (exclusive) begin
    excl_t location = '{addr:   item.m_awaddr,
                        len:    item.m_awlen,
                        size:   item.m_awsize,
                        burst:  item.m_awburst,
                        region: item.m_awregion,
                        cache:  item.m_awcache,
                        prot:   item.m_awprot};

    succeeds = m_monitors.exists(exp.m_id) && m_monitors[exp.m_id] == location;
  end
  exp.m_bresp = (exclusive && succeeds) ? RespExOkay : RespOkay;
  exp.m_dn    = succeeds ? DnWrite : DnNone;

  if (succeeds) begin
    exp.m_mem_bytes = bytes;
    foreach (bytes[addr]) begin
      m_mem[addr] = bytes[addr];
    end
    clear_monitors(bytes);
  end
endfunction : predict_write

function bit [7:0] axi_riscv_atomics_predictor::mem_byte(addr_t addr);
  if (m_mem.exists(addr)) begin
    return m_mem[addr];
  end
  return cfg.m_sub_cfg.m_default_byte;
endfunction : mem_byte

function void axi_riscv_atomics_predictor::clear_monitors(const ref bit [7:0] bytes[addr_t]);
  id_t ids[$];

  foreach (m_monitors[id]) begin
    addr_t num_bytes = addr_t'(m_monitors[id].len + 1) << m_monitors[id].size;

    for (addr_t addr = m_monitors[id].addr; addr < m_monitors[id].addr + num_bytes; addr++) begin
      if (bytes.exists(addr)) begin
        ids.push_back(id);
        break;
      end
    end
  end
  foreach (ids[i]) begin
    m_monitors.delete(ids[i]);
  end
endfunction : clear_monitors
