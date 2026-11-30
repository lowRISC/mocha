// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`uvm_analysis_imp_decl(_cfg)
`uvm_analysis_imp_decl(_tag)
`uvm_analysis_imp_decl(_mem)

// Takes every completed access on the configuration and tagged subordinates, in the order the
// accesses complete, asks tagctrl_predictor what it expects, compares, then hands the access to
// the predictor. It holds no rule of the specification: those are in the predictor and the
// expectations it returns. The stimulus runs one access at a time, so the order of completion
// is the order the DUT served them in. An access that matched its expectation is sampled for
// coverage.
//
// Each tagged access is also matched, in order, with the next transaction on the untagged
// manager that the predictor does not count as the controller's own.
class tagctrl_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(tagctrl_scoreboard)

  // Set by the env before build_phase
  tagctrl_env_cfg cfg;

  uvm_analysis_imp_cfg #(axi_mon_item, tagctrl_scoreboard) cfg_imp;
  uvm_analysis_imp_tag #(axi_mon_item, tagctrl_scoreboard) tag_imp;
  uvm_analysis_imp_mem #(axi_mon_item, tagctrl_scoreboard) mem_imp;

  // Reset of the DUT, from the tagged subordinate's reset monitor
  uvm_analysis_imp #(axi_reset_item, tagctrl_scoreboard) reset_imp;

  tagctrl_predictor m_predictor;

  // Built when cfg.en_cov is set
  tagctrl_env_cov m_cov;

  // Transactions on the untagged manager not matched yet, and tagged accesses whose forward has
  // not been seen yet, oldest first
  local axi_mon_item    m_mem_items[$];
  local tagctrl_fwd_exp m_fwd_exps[$];

  // Read bytes compared, chunks whose tag was required clear, chunks whose tag was required set,
  // and forwards compared
  int unsigned n_bytes_checked;
  int unsigned n_clear_tags_checked;
  int unsigned n_set_tags_checked;
  int unsigned n_fwds_checked;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern function void check_phase(uvm_phase phase);
  extern function void report_phase(uvm_phase phase);

  // Class specific methods
  extern function void write(axi_reset_item item);

  // Returns whether the access matched
  extern local function bit compare(string id, tagctrl_exp exp, axi_mon_item item);

  extern function void write_cfg(axi_mon_item item);
  extern function void write_tag(axi_mon_item item);
  extern function void write_mem(axi_mon_item item);

  // Pair each tagged access waiting for its forward with the oldest transaction on the untagged
  // manager, passing over the controller's own
  extern local function void match_fwds();

  extern local function void print_users(axi_mon_item item);
  extern local function void sample_cfg(tagctrl_cfg_exp exp, axi_mon_item item);
  extern local function void sample_tag(tagctrl_tag_exp exp);
endclass : tagctrl_scoreboard


function tagctrl_scoreboard::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void tagctrl_scoreboard::build_phase(uvm_phase phase);
  super.build_phase(phase);
  if (cfg == null) begin
    `uvm_fatal("scoreboard", "cfg is null")
  end
  cfg_imp     = new("cfg_imp", this);
  tag_imp     = new("tag_imp", this);
  mem_imp     = new("mem_imp", this);
  reset_imp   = new("reset_imp", this);
  m_predictor = tagctrl_predictor::type_id::create("m_predictor");
  m_predictor.init_start          = cfg.init_start;
  m_predictor.init_locked         = cfg.init_locked;
  m_predictor.init_covered_base   = cfg.init_covered_base;
  m_predictor.init_covered_top    = cfg.init_covered_top;
  m_predictor.init_tag_table_base = cfg.init_tag_table_base;
  m_predictor.reset();
  if (cfg.en_cov) begin
    m_cov = tagctrl_env_cov::type_id::create("m_cov");
  end
endfunction : build_phase

function void tagctrl_scoreboard::check_phase(uvm_phase phase);
  super.check_phase(phase);
  if (cfg.check_zeroing_seen && m_predictor.started_without_zeroing()) begin
    `uvm_error("cfg", "Status never showed Zeroing after start")
  end
  // A test that requires set tags must not pass without having checked one
  if (n_set_tags_checked < cfg.min_set_tags_checked) begin
    `uvm_error("tag", $sformatf("%0d set tags checked, the test requires %0d",
                                n_set_tags_checked, cfg.min_set_tags_checked))
  end
  foreach (m_fwd_exps[i]) begin
    `uvm_error("mem", $sformatf("The tagged access at 0x%0h was never forwarded",
                                m_fwd_exps[i].tag_item.get_addr()))
  end
  foreach (m_mem_items[i]) begin
    if (!m_predictor.is_own_request(m_mem_items[i])) begin
      `uvm_error("mem", $sformatf("The access at 0x%0h on the untagged manager is no forward",
                                  m_mem_items[i].get_addr()))
    end
  end
endfunction : check_phase

function void tagctrl_scoreboard::report_phase(uvm_phase phase);
  super.report_phase(phase);
  `uvm_info("scoreboard",
            $sformatf("Checked %0d read bytes, %0d clear tags, %0d set tags, %0d forwards",
                      n_bytes_checked, n_clear_tags_checked, n_set_tags_checked,
                      n_fwds_checked), UVM_LOW)
endfunction : report_phase

function void tagctrl_scoreboard::write(axi_reset_item item);
  if (item.m_in_reset) begin
    m_predictor.reset();
    m_mem_items.delete();
    m_fwd_exps.delete();
    if (cfg.en_cov) begin
      m_cov.reset();
    end
  end
endfunction : write

function bit tagctrl_scoreboard::compare(string id, tagctrl_exp exp, axi_mon_item item);
  string errors[$];
  exp.compare(item, errors);
  foreach (errors[i]) begin
    `uvm_error(id, errors[i])
  end
  n_bytes_checked      += exp.n_bytes_checked;
  n_clear_tags_checked += exp.n_clear_tags_checked;
  n_set_tags_checked   += exp.n_set_tags_checked;
  return errors.size() == 0;
endfunction : compare

function void tagctrl_scoreboard::write_cfg(axi_mon_item item);
  tagctrl_cfg_exp exp = m_predictor.expect_cfg(item);
  if (compare("cfg", exp, item) && cfg.en_cov) begin
    sample_cfg(exp, item);
  end
  m_predictor.observe_cfg(item);
endfunction : write_cfg

function void tagctrl_scoreboard::write_tag(axi_mon_item item);
  tagctrl_tag_exp exp;

  if (uvm_report_enabled(UVM_HIGH, UVM_INFO, "tag")) begin
    print_users(item);
  end
  exp = m_predictor.expect_tag(item);
  if (compare("tag", exp, item) && cfg.en_cov) begin
    sample_tag(exp);
  end
  m_fwd_exps.push_back(m_predictor.expect_fwd(item));
  match_fwds();
  m_predictor.observe_tag(item);
endfunction : write_tag

function void tagctrl_scoreboard::write_mem(axi_mon_item item);
  m_mem_items.push_back(item);
  match_fwds();
endfunction : write_mem

function void tagctrl_scoreboard::match_fwds();
  while (m_fwd_exps.size() > 0 && m_mem_items.size() > 0) begin
    axi_mon_item item = m_mem_items.pop_front();
    if (m_predictor.is_own_request(item)) begin
      continue;
    end
    void'(compare("mem", m_fwd_exps.pop_front(), item));
    n_fwds_checked++;
  end
endfunction : match_fwds

function void tagctrl_scoreboard::print_users(axi_mon_item item);
  axi_mon_write_item wr;
  axi_mon_read_item  rd;
  string             users;

  if ($cast(wr, item)) begin
    foreach (wr.m_wuser[n]) begin
      users = {users, $sformatf("%0b", wr.m_wuser[n][0])};
    end
    `uvm_info("tag", $sformatf("write 0x%0h, WUSER per beat %s", wr.m_awaddr, users), UVM_HIGH)
  end else begin
    void'($cast(rd, item));
    foreach (rd.m_ruser[n]) begin
      users = {users, $sformatf("%0b", rd.m_ruser[n][0])};
    end
    `uvm_info("tag", $sformatf("read 0x%0h, RUSER per beat %s", rd.m_araddr, users), UVM_HIGH)
  end
endfunction : print_users

function void tagctrl_scoreboard::sample_cfg(tagctrl_cfg_exp exp, axi_mon_item item);
  axi_mon_write_item wr;
  axi_mon_read_item  rd;
  bit [63:0]         mask;

  if ($cast(rd, item)) begin
    m_cov.cfg_access_cg.sample(exp.offset, 1'b0);
    if (exp.is_status) begin
      m_cov.sample_status(rd.m_rdata[0][63:0]);
    end
    return;
  end
  void'($cast(wr, item));
  m_cov.cfg_access_cg.sample(exp.offset, 1'b1);
  if (exp.offset != RegControl) begin
    return;
  end
  for (int i = 0; i < 8; i++) begin
    mask[8*i +: 8] = {8{wr.m_wstrb[0][i] === 1'b1}};
  end
  m_cov.sample_control(wr.m_wdata[0][63:0] & mask);
endfunction : sample_cfg

function void tagctrl_scoreboard::sample_tag(tagctrl_tag_exp exp);
  foreach (exp.roundtrip_tags[c]) begin
    m_cov.tag_roundtrip_cg.sample(exp.roundtrip_tags[c], exp.n_chunks);
  end
endfunction : sample_tag
