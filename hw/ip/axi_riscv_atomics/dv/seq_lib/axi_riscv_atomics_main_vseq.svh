// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The constrained-random accesses of a few RISC-V harts, one AXI ID each: loads and stores of data,
// and LR/SC pairs on words that loads may read and that some stores write before the SC. A hart
// with no LR waiting for its SC sometimes sends an SC alone. Each access waits for the response of
// the previous one. Every run starts with an SC of each kind, after its LR, after a store to its
// word and with no LR, then a load of the word.
//
// An SC goes to the word of the LR of its hart, or comes from a hart with no LR waiting. Each word
// has one size for the whole run, and a store writes a reserved word whole or leaves its block
// alone. The outcome of every SC then follows AMBA AXI H.c A7.2, which the RISC-V A extension
// allows.
// TODO(#939): let a store write part of a reserved word once the adapter ends the reservation.
//
// m_seq_cfg holds the knobs of the run, which the test hands over before the sequence starts.
// plan() picks every access of the run from them before the first one.
class axi_riscv_atomics_main_vseq extends axi_riscv_atomics_base_vseq;
  `uvm_object_utils(axi_riscv_atomics_main_vseq)

  // Knobs of the run, set by the test
  axi_riscv_atomics_seq_cfg m_seq_cfg;

  // The accesses of the run, in order
  protected axi_riscv_atomics_seq_item m_plan[$];

  // The size of each LR/SC word, as log2 of its bytes
  protected bit [AxiSizeWidth-1:0] m_word_sizes[];

  // The offset of each LR/SC word in its block, 4 for a word on the upper half of a doubleword
  protected addr_t m_word_offsets[];

  // plan() has run
  local bit m_planned;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods
  // Pick the accesses of the run from the knobs
  //
  // body() calls it unless the test already has, which lets the test read num_of_kind() before
  // the sequence starts.
  extern function void plan();

  // Return the number of accesses of kind kind that plan() picked
  extern function int unsigned num_of_kind(axi_riscv_atomics_access_e kind);

  // Return an access of kind kind from the hart with ID id to LR/SC word word
  extern protected function axi_riscv_atomics_seq_item word_access(axi_riscv_atomics_access_e kind,
                                                                   id_t id, int unsigned word);

  // Return an LR or an SC of the hart with ID id. open_lrs holds the LRs waiting for their SC.
  extern protected function axi_riscv_atomics_seq_item pick_lrsc(
      id_t id, ref axi_riscv_atomics_seq_item open_lrs[id_t]);

  // Return a store of the hart with ID id, to the word of a waiting LR or to the data page
  extern protected function axi_riscv_atomics_seq_item pick_store(
      id_t id, const ref axi_riscv_atomics_seq_item open_lrs[id_t]);

  // Return a load of the hart with ID id, from an LR/SC word or from the data page
  extern protected function axi_riscv_atomics_seq_item pick_load(id_t id);

  // Return the LR/SC word at addr
  extern local function int unsigned word_at(addr_t addr);
endclass : axi_riscv_atomics_main_vseq


function axi_riscv_atomics_main_vseq::new(string name = "");
  super.new(name);
endfunction : new

task axi_riscv_atomics_main_vseq::body();
  `DV_CHECK_FATAL(m_seq_cfg != null, "The test has not handed over m_seq_cfg")
  if (!m_planned) begin
    plan();
  end
  foreach (m_plan[i]) begin
    axi_riscv_atomics_access_seq access = axi_riscv_atomics_access_seq::type_id::create("access");

    `uvm_info(`gfn, {"Access: ", m_plan[i].convert2string()}, UVM_HIGH)
    access.m_item    = m_plan[i];
    access.m_mgr_sqr = m_mgr_sqr;
    access.start(null, this);
  end
endtask : body

function void axi_riscv_atomics_main_vseq::plan();
  axi_riscv_atomics_seq_item open_lrs[id_t];
  id_t                       hart;
  id_t                       other_hart;
  int unsigned               word;

  `DV_CHECK_FATAL(m_seq_cfg != null, "The test has not handed over m_seq_cfg")
  hart = $urandom_range(m_seq_cfg.num_ids - 1);
  word = $urandom_range(m_seq_cfg.num_lrsc_words - 1);
  // The store comes from another hart when there is one
  do begin
    other_hart = $urandom_range(m_seq_cfg.num_ids - 1);
  end while (m_seq_cfg.num_ids > 1 && other_hart == hart);

  m_word_sizes   = new[m_seq_cfg.num_lrsc_words];
  m_word_offsets = new[m_seq_cfg.num_lrsc_words];
  foreach (m_word_sizes[i]) begin
    m_word_sizes[i]   = $urandom_range(3, 2);
    m_word_offsets[i] = (m_word_sizes[i] == 2) ? 4 * $urandom_range(1) : 0;
  end

  // An SC that succeeds, an SC after a store to its word, an SC with no LR and a load of the word
  m_plan = '{word_access(AccessLr, hart, word),
             word_access(AccessSc, hart, word),
             word_access(AccessLr, hart, word),
             word_access(AccessStore, other_hart, word),
             word_access(AccessSc, hart, word),
             word_access(AccessSc, hart, word),
             word_access(AccessLoad, other_hart, word)};

  while (m_plan.size() < m_seq_cfg.num_accesses) begin
    id_t         id  = $urandom_range(m_seq_cfg.num_ids - 1);
    int unsigned pct = $urandom_range(99);

    if (pct < m_seq_cfg.lrsc_pct) begin
      m_plan.push_back(pick_lrsc(id, open_lrs));
    end else if (pct < m_seq_cfg.lrsc_pct + m_seq_cfg.store_pct) begin
      m_plan.push_back(pick_store(id, open_lrs));
    end else begin
      m_plan.push_back(pick_load(id));
    end
  end
  m_planned = 1'b1;
endfunction : plan

function int unsigned axi_riscv_atomics_main_vseq::num_of_kind(axi_riscv_atomics_access_e kind);
  int unsigned num = 0;

  foreach (m_plan[i]) begin
    if (m_plan[i].m_kind == kind) begin
      num++;
    end
  end
  return num;
endfunction : num_of_kind

function axi_riscv_atomics_seq_item axi_riscv_atomics_main_vseq::word_access(
    axi_riscv_atomics_access_e kind, id_t id, int unsigned word);
  axi_riscv_atomics_seq_item item = axi_riscv_atomics_seq_item::type_id::create("item");

  item.m_kind = kind;
  item.m_id   = id;
  item.m_addr = LrscBase + word * LrscBlockBytes + m_word_offsets[word];
  item.m_size = m_word_sizes[word];
  item.m_len  = 0;
  return item;
endfunction : word_access

function axi_riscv_atomics_seq_item axi_riscv_atomics_main_vseq::pick_lrsc(
    id_t id, ref axi_riscv_atomics_seq_item open_lrs[id_t]);
  axi_riscv_atomics_seq_item item;
  bit                        lone_sc;

  if (open_lrs.exists(id)) begin
    // The SC of the waiting LR
    item = word_access(AccessSc, id, word_at(open_lrs[id].m_addr));
    open_lrs.delete(id);
    return item;
  end

  lone_sc = $urandom_range(99) < m_seq_cfg.lone_sc_pct;
  item = word_access(lone_sc ? AccessSc : AccessLr, id,
                     $urandom_range(m_seq_cfg.num_lrsc_words - 1));
  if (!lone_sc) begin
    open_lrs[id] = item;
  end
  return item;
endfunction : pick_lrsc

function axi_riscv_atomics_seq_item axi_riscv_atomics_main_vseq::pick_store(
    id_t id, const ref axi_riscv_atomics_seq_item open_lrs[id_t]);
  axi_riscv_atomics_seq_item item;

  if (open_lrs.size() > 0 && $urandom_range(99) < m_seq_cfg.break_pct) begin
    id_t ids[$];

    // A store of the whole word of a waiting LR, from any hart
    foreach (open_lrs[lr_id]) begin
      ids.push_back(lr_id);
    end
    ids.shuffle();
    return word_access(AccessStore, id, word_at(open_lrs[ids[0]].m_addr));
  end

  item = axi_riscv_atomics_seq_item::type_id::create("item");
  `DV_CHECK_RANDOMIZE_WITH_FATAL(item,
    m_kind == AccessStore;
    m_id == local::id;
    m_size <= 3;
    m_len <= 7;
    m_addr inside {[DataBase:DataBase + DataBytes - 1]};
    m_addr + ((m_len + 1) << m_size) <= DataBase + DataBytes;)
  return item;
endfunction : pick_store

function axi_riscv_atomics_seq_item axi_riscv_atomics_main_vseq::pick_load(id_t id);
  axi_riscv_atomics_seq_item item = axi_riscv_atomics_seq_item::type_id::create("item");

  `DV_CHECK_RANDOMIZE_WITH_FATAL(item,
    m_kind == AccessLoad;
    m_id == local::id;
    m_size <= 3;
    m_len <= 7;
    (m_addr >= DataBase) dist {1'b1 := 1, 1'b0 := 1};
    (m_addr >= DataBase) -> (m_addr < DataBase + DataBytes &&
                             m_addr + ((m_len + 1) << m_size) <= DataBase + DataBytes);
    (m_addr < DataBase) -> (m_addr >= LrscBase && m_len == 0 && m_size == 3 &&
                            m_addr < LrscBase + local::m_seq_cfg.num_lrsc_words * LrscBlockBytes &&
                            (m_addr % LrscBlockBytes) == 0);)
  return item;
endfunction : pick_load

function int unsigned axi_riscv_atomics_main_vseq::word_at(addr_t addr);
  return (addr - LrscBase) / LrscBlockBytes;
endfunction : word_at
