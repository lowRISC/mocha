// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class top_chip_dv_axi_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(top_chip_dv_axi_scoreboard)

  // Device-side AXI ID.
  typedef bit [top_pkg::AxiDevIdWidth-1:0] dev_id_t;

  axi_addr_range_t mem_map[$];
  string           default_subordinate_id = "INTERNAL_XBAR_DEFAULT";

  // The sw_dv window is a simulation-only sink and no agent takes its subordinate tap, so
  // nothing will ever arrive to match a manager access. It is excluded from routing comparison.
  string           sw_dv_window_id = "sim_sw_dv_window";

  // Set by the environment. check_phase reads exp_axi_traffic from it.
  top_chip_dv_env_cfg cfg;

  `uvm_analysis_imp_decl(_mgr0_cva6)
  `uvm_analysis_imp_decl(_mgr1_dm_host)
  `uvm_analysis_imp_decl(_sub0_romctrlmem)
  `uvm_analysis_imp_decl(_sub1_sram)
  `uvm_analysis_imp_decl(_sub2_mailbox)
  `uvm_analysis_imp_decl(_sub3_tlcrossbar)
  `uvm_analysis_imp_decl(_sub4_dram)
  `uvm_analysis_imp_decl(_sub5_dm_dev)
  `uvm_analysis_imp_decl(_sub6_restofchip)
  `uvm_analysis_imp_decl(_sub7_top_port_interface)
  `uvm_analysis_imp_decl(_reset)

  uvm_analysis_imp_mgr0_cva6        #(axi_mon_item, top_chip_dv_axi_scoreboard) mgr0_cva6_imp;
  uvm_analysis_imp_mgr1_dm_host     #(axi_mon_item, top_chip_dv_axi_scoreboard) mgr1_dm_host_imp;
  uvm_analysis_imp_sub0_romctrlmem  #(axi_mon_item, top_chip_dv_axi_scoreboard) sub0_romctrlmem_imp;
  uvm_analysis_imp_sub1_sram        #(axi_mon_item, top_chip_dv_axi_scoreboard) sub1_sram_imp;
  uvm_analysis_imp_sub2_mailbox     #(axi_mon_item, top_chip_dv_axi_scoreboard) sub2_mailbox_imp;
  uvm_analysis_imp_sub3_tlcrossbar  #(axi_mon_item, top_chip_dv_axi_scoreboard) sub3_tlcrossbar_imp;
  uvm_analysis_imp_sub4_dram        #(axi_mon_item, top_chip_dv_axi_scoreboard) sub4_dram_imp;
  uvm_analysis_imp_sub5_dm_dev      #(axi_mon_item, top_chip_dv_axi_scoreboard) sub5_dm_dev_imp;
  uvm_analysis_imp_sub6_restofchip  #(axi_mon_item, top_chip_dv_axi_scoreboard) sub6_restofchip_imp;
  uvm_analysis_imp_sub7_top_port_interface #(
    axi_mon_item,
    top_chip_dv_axi_scoreboard
  ) sub7_top_port_interface_imp;
  uvm_analysis_imp_reset            #(axi_reset_item, top_chip_dv_axi_scoreboard) reset_imp;

  // A transaction sits in one of these queues. Expected_queue holds manager completions awaiting
  // their subordinate counterpart, actual_queue the reverse.
  // Both empty means every observed transaction has been matched.
  //
  // The key includes the direction because AXI orders nothing between the read and write channels,
  // even for the same ID, and Mocha reuses IDs across directions (hpdcache drives all-ones for
  // both uncached reads and uncached writes). Sharing one FIFO would let a B response pop a queued
  // read, depending only on which arbiter won that cycle.
  protected axi_mon_item expected_queue[string][axi_dir_e][dev_id_t][$];
  protected axi_mon_item actual_queue[string][axi_dir_e][dev_id_t][$];

  // Set once the environment has seen the scoreboard fully drained and is ending the run phase.
  // The CPU traffic persists through shutdown.
  protected bit recording_stopped;

  // Set while the AXI fabric reset is asserted. Queued transactions are flushed
  protected bit under_reset;

  // Manager/subordinate pairs actually compared. An empty pair of queues is the normal state for
  // most of a run, so "nothing left over" on its own does not mean anything was ever checked.
  // check_phase reports a run that ends with this at zero rather than passing silently.
  protected int unsigned matched_count;

  extern function new(string name, uvm_component parent);
  extern virtual function void build_phase(uvm_phase phase);
  // Record a subordinate address range from its base and size.
  extern protected function void add_mem_range(string name,
                                               bit [63:0] start_addr,
                                               bit [63:0] addr_size);
  // Device-side ID observed at a subordinate port (already carries the host index).
  extern protected function dev_id_t get_dev_id(bit [63:0] raw_id);
  // Device-side ID for a manager transaction: prepend the host index to its slave-side ID.
  extern protected function dev_id_t mgr_dev_id(int unsigned host_idx, bit [63:0] raw_id);
  // Return the subordinate range name that contains addr, or the default target.
  extern protected function string addr_to_mem_range(bit [63:0] addr);
  extern virtual function void perform_comparison(axi_mon_item exp,
                                                  axi_mon_item act,
                                                  string sub);

  // Match/queue a manager completion for host host_idx.
  extern protected function void record_manager_completion(axi_mon_item tr, int unsigned host_idx);

  // True when every response beat handed to the manager was a decode error.
  extern protected function bit got_decerr(axi_mon_item tr);

  // True when some subordinate tap is still holding an unmatched transaction with this ID.
  extern protected function bit seen_at_any_subordinate(dev_id_t did, axi_dir_e dir);

  // True when every observed transaction has been matched on both sides.
  // This is what the environment waits on before ending the run phase.
  extern virtual function bit is_drained();

  // Stop accepting new observations. Called by the environment once is_drained() has held.
  extern virtual function void stop_recording();

  extern virtual function void write_mgr0_cva6(axi_mon_item tr);
  extern virtual function void write_mgr1_dm_host(axi_mon_item tr);
  extern virtual function void write_sub0_romctrlmem(axi_mon_item tr);
  extern virtual function void write_sub1_sram(axi_mon_item tr);
  extern virtual function void write_sub2_mailbox(axi_mon_item tr);
  extern virtual function void write_sub3_tlcrossbar(axi_mon_item tr);
  extern virtual function void write_sub4_dram(axi_mon_item tr);
  extern virtual function void write_sub5_dm_dev(axi_mon_item tr);
  extern virtual function void write_sub6_restofchip(axi_mon_item tr);
  extern virtual function void write_sub7_top_port_interface(axi_mon_item tr);

  extern protected function void check_subordinate_arrival(axi_mon_item act, string sub_id);
  extern virtual function void write_reset(axi_reset_item item);
  extern virtual function void reset();
  extern virtual function void check_phase(uvm_phase phase);

endclass : top_chip_dv_axi_scoreboard

function top_chip_dv_axi_scoreboard::new(string name, uvm_component parent);
  super.new(name, parent);
  mgr0_cva6_imp               = new("mgr0_cva6_imp", this);
  mgr1_dm_host_imp            = new("mgr1_dm_host_imp", this);
  sub0_romctrlmem_imp         = new("sub0_romctrlmem_imp", this);
  sub1_sram_imp               = new("sub1_sram_imp", this);
  sub2_mailbox_imp            = new("sub2_mailbox_imp", this);
  sub3_tlcrossbar_imp         = new("sub3_tlcrossbar_imp", this);
  sub4_dram_imp               = new("sub4_dram_imp", this);
  sub5_dm_dev_imp             = new("sub5_dm_dev_imp", this);
  sub6_restofchip_imp         = new("sub6_restofchip_imp", this);
  sub7_top_port_interface_imp = new("sub7_top_port_interface_imp", this);
  reset_imp                   = new("reset_imp", this);
endfunction : new

function void top_chip_dv_axi_scoreboard::build_phase(uvm_phase phase);
  super.build_phase(phase);

  // Mirrors the crossbar's addr_map ("AXI crossbar address mapping" in top_chip_system.sv). The
  // bases and lengths come from the same top_pkg constants so those cannot drift, but the set of
  // entries is duplicated: adding a device to the crossbar means adding one here too. The RTL
  // sizes its rule array with AxiXbarDevices, so the check below catches exactly that omission.
  add_mem_range("sub0_romctrlmem", top_pkg::RomCtrlMemBase, top_pkg::RomCtrlMemLength);
  add_mem_range("sub1_sram", top_pkg::SRAMBase, top_pkg::SRAMLength);
  add_mem_range("sub2_mailbox", top_pkg::MailboxBase, top_pkg::MailboxLength);
  add_mem_range("sub3_tlcrossbar", top_pkg::TlCrossbarBase, top_pkg::TlCrossbarLength);
  add_mem_range("sub4_dram", top_pkg::DRAMBase, top_pkg::DRAMUsableLength);
  add_mem_range("sub5_dm_dev", top_pkg::DebugMemBase, top_pkg::DebugMemLength);
  add_mem_range("sub6_restofchip", top_pkg::RestOfChipBase, top_pkg::RestOfChipLength);
  add_mem_range("sub7_top_port_interface",
                top_pkg::TopPortInterfaceBase,
                top_pkg::TopPortInterfaceLength);
  add_mem_range(sw_dv_window_id, top_pkg::SwDvWindowBase, top_pkg::SwDvWindowLength);

  `DV_CHECK_EQ_FATAL(mem_map.size(), top_pkg::AxiXbarDevices)
endfunction : build_phase

function void top_chip_dv_axi_scoreboard::add_mem_range(string name,
                                                        bit [63:0] start_addr,
                                                        bit [63:0] addr_size);
  bit [63:0] end_addr = start_addr + addr_size - 1;
  mem_map.push_back('{name, start_addr, end_addr});
endfunction : add_mem_range

function top_chip_dv_axi_scoreboard::dev_id_t
  top_chip_dv_axi_scoreboard::get_dev_id(bit [63:0] raw_id);
  bit [63:0] mask = (64'(1) << top_pkg::AxiDevIdWidth) - 1;
  return dev_id_t'(raw_id & mask);
endfunction : get_dev_id

function top_chip_dv_axi_scoreboard::dev_id_t
  top_chip_dv_axi_scoreboard::mgr_dev_id(int unsigned host_idx, bit [63:0] raw_id);
  bit [63:0] id_mask = (64'(1) << top_pkg::AxiIdWidth) - 1;
  return dev_id_t'((raw_id & id_mask) | (host_idx << top_pkg::AxiIdWidth));
endfunction : mgr_dev_id

function string top_chip_dv_axi_scoreboard::addr_to_mem_range(bit [63:0] addr);
  foreach (mem_map[i]) begin
    if (addr >= mem_map[i].start_addr && addr <= mem_map[i].end_addr) begin
      return mem_map[i].subordinate_name;
    end
  end
  return default_subordinate_id;
endfunction : addr_to_mem_range

function void top_chip_dv_axi_scoreboard::perform_comparison(axi_mon_item exp,
                                                             axi_mon_item act,
                                                             string sub);
  dev_id_t did = get_dev_id(act.get_id());

  matched_count++;

  // If directions disagree, flag it rather than comparing.
  if (exp.get_dir() != act.get_dir()) begin
    `uvm_error("SCB_DIR_MISMATCH",
               $sformatf("Direction mismatch on %s ID:%h: exp=%s act=%s",
                         sub, did, exp.get_dir().name(), act.get_dir().name()))
    return;
  end

  if (act.get_dir() == AXI_WRITE) begin
    axi_mon_write_item a, e;
    `DV_CHECK_FATAL($cast(a, act))
    `DV_CHECK_FATAL($cast(e, exp))
    // The crossbar passes the whole AW payload through unchanged, so every field is checked. AWUSER
    // matters most on Mocha: it carries the capability tag.
    if (a.m_awaddr   !== e.m_awaddr   || a.m_awlen  !== e.m_awlen  ||
        a.m_awsize   !== e.m_awsize   || a.m_awburst !== e.m_awburst ||
        a.m_awlock   !== e.m_awlock   || a.m_awcache !== e.m_awcache ||
        a.m_awprot   !== e.m_awprot   || a.m_awqos  !== e.m_awqos   ||
        a.m_awregion !== e.m_awregion || a.m_awuser !== e.m_awuser) begin
      `uvm_error("SCB_ATTR_WR",
                 $sformatf({"Write attribute mismatch on %s ID:%h: ",
                             "act={addr:%h len:%h size:%h burst:%h lock:%b cache:%b prot:%b ",
                             "qos:%h region:%h user:%h} ",
                             "exp={addr:%h len:%h size:%h burst:%h lock:%b cache:%b prot:%b ",
                             "qos:%h region:%h user:%h}"},
                            sub, did,
                            a.m_awaddr, a.m_awlen, a.m_awsize, a.m_awburst, a.m_awlock,
                            a.m_awcache, a.m_awprot, a.m_awqos, a.m_awregion, a.m_awuser,
                            e.m_awaddr, e.m_awlen, e.m_awsize, e.m_awburst, e.m_awlock,
                            e.m_awcache, e.m_awprot, e.m_awqos, e.m_awregion, e.m_awuser))
    end
    if (a.m_wdata !== e.m_wdata) begin
      `uvm_error("SCB_WDATA",
                 $sformatf("Write data mismatch on %s ID:%h: act=%p exp=%p",
                           sub, did, a.m_wdata, e.m_wdata))
    end
    if (a.m_wstrb !== e.m_wstrb) begin
      `uvm_error("SCB_WSTRB",
                 $sformatf("Write strobe mismatch on %s ID:%h: act=%p exp=%p",
                           sub, did, a.m_wstrb, e.m_wstrb))
    end
    // WUSER is per beat and carries the capability tag, so check it beat by beat.
    if (a.m_wuser.size() != e.m_wuser.size()) begin
      `uvm_error("SCB_WUSER",
                 $sformatf("WUSER beat count mismatch on %s ID:%h: act=%0d exp=%0d",
                           sub, did, a.m_wuser.size(), e.m_wuser.size()))
    end else begin
      foreach (a.m_wuser[i]) begin
        if (a.m_wuser[i] !== e.m_wuser[i]) begin
          `uvm_error("SCB_WUSER",
                     $sformatf("WUSER mismatch on %s ID:%h beat %0d: act=%h exp=%h",
                               sub, did, i, a.m_wuser[i], e.m_wuser[i]))
        end
      end
    end
    if (a.m_bresp !== e.m_bresp) begin
      `uvm_error("SCB_BRESP",
                 $sformatf("Write response mismatch on %s ID:%h: act=%h exp=%h",
                           sub, did, a.m_bresp, e.m_bresp))
    end
    if (a.m_buser !== e.m_buser) begin
      `uvm_error("SCB_BUSER",
                 $sformatf("BUSER mismatch on %s ID:%h: act=%h exp=%h",
                           sub, did, a.m_buser, e.m_buser))
    end
  end else begin
    axi_mon_read_item a, e;
    `DV_CHECK_FATAL($cast(a, act))
    `DV_CHECK_FATAL($cast(e, exp))
    if (a.m_araddr   !== e.m_araddr   || a.m_arlen  !== e.m_arlen  ||
        a.m_arsize   !== e.m_arsize   || a.m_arburst !== e.m_arburst ||
        a.m_arlock   !== e.m_arlock   || a.m_arcache !== e.m_arcache ||
        a.m_arprot   !== e.m_arprot   || a.m_arqos  !== e.m_arqos   ||
        a.m_arregion !== e.m_arregion || a.m_aruser !== e.m_aruser) begin
      `uvm_error("SCB_ATTR_RD",
                 $sformatf({"Read attribute mismatch on %s ID:%h: ",
                             "act={addr:%h len:%h size:%h burst:%h lock:%b cache:%b prot:%b ",
                             "qos:%h region:%h user:%h} ",
                             "exp={addr:%h len:%h size:%h burst:%h lock:%b cache:%b prot:%b ",
                             "qos:%h region:%h user:%h}"},
                            sub, did,
                            a.m_araddr, a.m_arlen, a.m_arsize, a.m_arburst, a.m_arlock,
                            a.m_arcache, a.m_arprot, a.m_arqos, a.m_arregion, a.m_aruser,
                            e.m_araddr, e.m_arlen, e.m_arsize, e.m_arburst, e.m_arlock,
                            e.m_arcache, e.m_arprot, e.m_arqos, e.m_arregion, e.m_aruser))
    end
    if (a.m_rdata !== e.m_rdata) begin
      `uvm_error("SCB_RDATA",
                 $sformatf("Read data mismatch on %s ID:%h: act=%p exp=%p",
                           sub, did, a.m_rdata, e.m_rdata))
    end
    if (a.m_rresp !== e.m_rresp) begin
      `uvm_error("SCB_RRESP",
                 $sformatf("Read response mismatch on %s ID:%h: act=%p exp=%p",
                           sub, did, a.m_rresp, e.m_rresp))
    end
    // RUSER is per beat and carries the capability tag back, so check it beat by beat.
    if (a.m_ruser.size() != e.m_ruser.size()) begin
      `uvm_error("SCB_RUSER",
                 $sformatf("RUSER beat count mismatch on %s ID:%h: act=%0d exp=%0d",
                           sub, did, a.m_ruser.size(), e.m_ruser.size()))
    end else begin
      foreach (a.m_ruser[i]) begin
        if (a.m_ruser[i] !== e.m_ruser[i]) begin
          `uvm_error("SCB_RUSER",
                     $sformatf("RUSER mismatch on %s ID:%h beat %0d: act=%h exp=%h",
                               sub, did, i, a.m_ruser[i], e.m_ruser[i]))
        end
      end
    end
  end
endfunction : perform_comparison

function void top_chip_dv_axi_scoreboard::record_manager_completion(axi_mon_item tr,
                                                                    int unsigned host_idx);
  bit    [63:0] addr = tr.get_addr();
  bit    [63:0] raw_id = tr.get_id();
  string        target_sub = addr_to_mem_range(addr);
  dev_id_t      did = mgr_dev_id(host_idx, raw_id);
  axi_dir_e     dir = tr.get_dir();

  if (under_reset || recording_stopped) return;

  if (target_sub == default_subordinate_id) begin
    // No address rule matches. en_default_mst_port_i is tied off (top_chip_system.sv), so the
    // crossbar answers from its own axi_err_slv and the transaction never reaches a subordinate
    // tap. CVA6 speculatively fetching past a mapped region gets here, so this is legal DUT
    // behaviour -- provided the manager really was given the decode error, and provided our
    // address map agrees with the crossbar's that nothing was routed anywhere.
    if (!got_decerr(tr)) begin
      `uvm_error("SCB_ADDR_DECODE",
                 $sformatf("Unmapped access to %h was not answered with DECERR: %s",
                           addr, tr.convert2string()))
    end else if (seen_at_any_subordinate(did, dir)) begin
      `uvm_error("SCB_ADDR_DECODE",
                 $sformatf({"Unmapped access to %h got DECERR but a subordinate saw ID %h: ",
                            "mem_map disagrees with the crossbar addr_map"}, addr, did))
    end else begin
      `uvm_info(`gfn, $sformatf("Expected decode error for unmapped access to %h", addr),
                UVM_MEDIUM)
    end
  end else if (target_sub == sw_dv_window_id) begin
    return;
  end else begin
    if (actual_queue.exists(target_sub) && actual_queue[target_sub].exists(dir) &&
        actual_queue[target_sub][dir].exists(did) &&
        actual_queue[target_sub][dir][did].size() > 0) begin
      axi_mon_item act_tr = actual_queue[target_sub][dir][did].pop_front();
      perform_comparison(tr, act_tr, target_sub);
    end else begin
      expected_queue[target_sub][dir][did].push_back(tr.item_clone());
    end
  end
endfunction : record_manager_completion

function bit top_chip_dv_axi_scoreboard::got_decerr(axi_mon_item tr);
  if (tr.get_dir() == AXI_WRITE) begin
    axi_mon_write_item w;
    `DV_CHECK_FATAL($cast(w, tr))
    return w.m_bresp == axi_write_response_item::BRespDecErr;
  end else begin
    axi_mon_read_item r;
    `DV_CHECK_FATAL($cast(r, tr))
    // A read with no beats tells us nothing, so do not let it pass as an expected decode error.
    if (r.m_rresp.size() == 0) return 1'b0;
    foreach (r.m_rresp[i]) begin
      if (r.m_rresp[i] != axi_read_data_item::RRespDecErr) return 1'b0;
    end
    return 1'b1;
  end
endfunction : got_decerr

function bit top_chip_dv_axi_scoreboard::seen_at_any_subordinate(dev_id_t did, axi_dir_e dir);
  // Matched on direction as well as ID: a DECERR read says nothing about a write that happens to
  // share its ID and is still waiting at some device.
  foreach (actual_queue[s]) begin
    if (actual_queue[s].exists(dir) && actual_queue[s][dir].exists(did) &&
        actual_queue[s][dir][did].size() > 0) return 1'b1;
  end
  return 1'b0;
endfunction : seen_at_any_subordinate

function void top_chip_dv_axi_scoreboard::stop_recording();
  recording_stopped = 1'b1;
endfunction : stop_recording

function bit top_chip_dv_axi_scoreboard::is_drained();
  foreach (expected_queue[s, d, i]) if (expected_queue[s][d][i].size() > 0) return 1'b0;
  foreach (actual_queue[s, d, i])   if (actual_queue[s][d][i].size()   > 0) return 1'b0;
  return 1'b1;
endfunction : is_drained

function void top_chip_dv_axi_scoreboard::write_mgr0_cva6(axi_mon_item tr);
  record_manager_completion(tr, int'(top_pkg::CVA6));
endfunction : write_mgr0_cva6

function void top_chip_dv_axi_scoreboard::write_mgr1_dm_host(axi_mon_item tr);
  record_manager_completion(tr, int'(top_pkg::DM_HOST));
endfunction : write_mgr1_dm_host

function void top_chip_dv_axi_scoreboard::check_subordinate_arrival(axi_mon_item act,
                                                                    string sub_id);
  dev_id_t  did = get_dev_id(act.get_id());
  axi_dir_e dir = act.get_dir();
  string    expected_sub;

  if (under_reset || recording_stopped) return;

  // Check routing before matching. If the transaction arrived at a port our address map does not
  // send it to, say so here: left to the queues it would surface later as an unrelated direction
  // or attribute mismatch, which sends the reader looking in the wrong place.
  expected_sub = addr_to_mem_range(act.get_addr());
  if (expected_sub != sub_id && expected_sub != default_subordinate_id &&
      expected_sub != sw_dv_window_id) begin
    `uvm_error("SCB_MISROUTE",
               $sformatf({"Transaction for %h arrived at %s but the address map sends it to %s ",
                          "(ID:%h %s)"}, act.get_addr(), sub_id, expected_sub, did, dir.name()))
    return;
  end

  if (expected_queue.exists(sub_id) && expected_queue[sub_id].exists(dir) &&
      expected_queue[sub_id][dir].exists(did) &&
      expected_queue[sub_id][dir][did].size() > 0) begin
    axi_mon_item exp_tr = expected_queue[sub_id][dir][did].pop_front();
    perform_comparison(exp_tr, act, sub_id);
  end else begin
    actual_queue[sub_id][dir][did].push_back(act.item_clone());
  end
endfunction : check_subordinate_arrival

function void top_chip_dv_axi_scoreboard::write_sub0_romctrlmem(axi_mon_item tr);
  check_subordinate_arrival(tr, "sub0_romctrlmem");
endfunction : write_sub0_romctrlmem

function void top_chip_dv_axi_scoreboard::write_sub1_sram(axi_mon_item tr);
  check_subordinate_arrival(tr, "sub1_sram");
endfunction : write_sub1_sram

function void top_chip_dv_axi_scoreboard::write_sub2_mailbox(axi_mon_item tr);
  check_subordinate_arrival(tr, "sub2_mailbox");
endfunction : write_sub2_mailbox

function void top_chip_dv_axi_scoreboard::write_sub3_tlcrossbar(axi_mon_item tr);
  check_subordinate_arrival(tr, "sub3_tlcrossbar");
endfunction : write_sub3_tlcrossbar

function void top_chip_dv_axi_scoreboard::write_sub4_dram(axi_mon_item tr);
  check_subordinate_arrival(tr, "sub4_dram");
endfunction : write_sub4_dram

function void top_chip_dv_axi_scoreboard::write_sub5_dm_dev(axi_mon_item tr);
  check_subordinate_arrival(tr, "sub5_dm_dev");
endfunction : write_sub5_dm_dev

function void top_chip_dv_axi_scoreboard::write_sub6_restofchip(axi_mon_item tr);
  check_subordinate_arrival(tr, "sub6_restofchip");
endfunction : write_sub6_restofchip

function void top_chip_dv_axi_scoreboard::write_sub7_top_port_interface(axi_mon_item tr);
  check_subordinate_arrival(tr, "sub7_top_port_interface");
endfunction : write_sub7_top_port_interface

function void top_chip_dv_axi_scoreboard::write_reset(axi_reset_item item);
  under_reset = item.m_in_reset;
  if (under_reset) reset();
endfunction : write_reset

function void top_chip_dv_axi_scoreboard::reset();
  expected_queue.delete();
  actual_queue.delete();
endfunction : reset

function void top_chip_dv_axi_scoreboard::check_phase(uvm_phase phase);
  super.check_phase(phase);

  if (!cfg.exp_axi_traffic) begin
    if (matched_count > 0) begin
      `uvm_error("SCB_UNEXPECTED_TRAFFIC",
                 $sformatf({"AXI scoreboard compared %0d transactions in a test in which every ",
                            "manager access should stall"}, matched_count))
    end
  end else if (matched_count == 0) begin
    `uvm_error("SCB_NO_COMPARISONS",
               {"AXI scoreboard compared zero transactions: nothing reached it from the taps, ",
                "so the checks below have not run on anything"})
  end else begin
    `uvm_info(`gfn, $sformatf("AXI scoreboard compared %0d transactions", matched_count), UVM_LOW)
  end

  foreach (expected_queue[s, d, i]) begin
    if (expected_queue[s][d][i].size() > 0) begin
      `uvm_error("SCB_DRAIN_DROP",
                 $sformatf("DROPPED: Manager request for %s (%s ID %h) lost", s, d.name(), i))
    end
  end

  foreach (actual_queue[s, d, i]) begin
    if (actual_queue[s][d][i].size() > 0) begin
      axi_mon_item t = actual_queue[s][d][i][0];
      bit [63:0] a = t.get_addr();
      `uvm_error("SCB_DRAIN_ERROR",
                 $sformatf({"ERROR: %s (%s ID %h) responded without a manager request: ",
                            "addr=%h (%0d leftover)"},
                           s, d.name(), i, a, actual_queue[s][d][i].size()))
    end
  end
endfunction : check_phase
