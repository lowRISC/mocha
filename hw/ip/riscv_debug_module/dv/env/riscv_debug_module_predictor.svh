// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`uvm_analysis_imp_decl(_jtag)
`uvm_analysis_imp_decl(_dmi_req)
`uvm_analysis_imp_decl(_dmi)
`uvm_analysis_imp_decl(_sba)
`uvm_analysis_imp_decl(_hart_req)
`uvm_analysis_imp_decl(_hart_txn)
`uvm_analysis_imp_decl(_pins)

// Reference model of the debug module, from the debug spec 0.13.2 and the debug memory map of
// debug-system.md, kept apart from the comparisons. It takes every access from the monitors and
// publishes one expectation per access, and the expected status pins at each change.
//
// A DMI write takes effect at its request, when the DTM has accepted it, and the DTM returns its
// response later. A read on either port that completes in between may see the state before or
// after the write, so its expectation carries one candidate value per state.
//
// The model covers what the V1 smoke test reaches: the DTM registers, dmcontrol, dmstatus,
// hartinfo, abstractcs and sbcs, the halt and resume of the hart through the debug ROM and the
// flags, the system bus accesses and the status pins. The abstract commands, the data and program
// buffer registers, the deactivation of the module and the contents of sbaddress0 and sbdata0
// come with the V2 tests that read them, and read unchecked until then.
class riscv_debug_module_predictor extends uvm_component;
  `uvm_component_utils(riscv_debug_module_predictor)

  // The values a read may return, one per state it may see, and the bits of them to check
  typedef struct {
    bus_data_t candidates[$];
    bus_data_t mask;
  } exp_data_t;

  // Set by the environment before build_phase
  riscv_debug_module_env_cfg cfg;

  uvm_analysis_imp_jtag #(jtag_item, riscv_debug_module_predictor)         m_jtag_imp;
  uvm_analysis_imp_dmi_req #(jtag_dmi_item, riscv_debug_module_predictor)  m_dmi_req_imp;
  uvm_analysis_imp_dmi #(jtag_dmi_item, riscv_debug_module_predictor)      m_dmi_imp;
  uvm_analysis_imp_sba #(sba_access_item, riscv_debug_module_predictor)    m_sba_imp;
  uvm_analysis_imp_hart_req #(axi_mon_item, riscv_debug_module_predictor)  m_hart_req_imp;
  uvm_analysis_imp_hart_txn #(axi_mon_item, riscv_debug_module_predictor)  m_hart_txn_imp;
  uvm_analysis_imp_pins #(riscv_debug_module_pins_item,
                          riscv_debug_module_predictor)                   m_pins_imp;

  uvm_analysis_port #(riscv_debug_module_exp_item) m_exp_port;

  // The state of the debug module, and the state before the DMI write in flight, null when none
  local riscv_debug_module_dm_state m_state;
  local riscv_debug_module_dm_state m_prev;

  // The expected data of each DMI read in flight, snapshot at its request
  local exp_data_t m_dmi_rd_exp[jtag_dmi_item];

  // The expected data of the reads in flight on the device port, by ID, snapshot at their request
  local exp_data_t m_dev_rd_exp[axi_id_t][$];

  // The DTM register that the TAP instruction register selects, null for an unmapped one, and the
  // status of the last DMI operation, sticky until dmireset (6.1.4)
  local uvm_reg   m_dtm_csr;
  local bit [1:0] m_dmistat;

  // When the DTM accepted each DMI request that triggers a system bus access, oldest first
  // (3.12.19 and 3.12.23), and when the DTM returned the first sbcs read that showed the block
  // idle after each of them
  local realtime m_sba_trigger_q[$];
  local realtime m_sba_done_q[$];

  // How many triggered system bus accesses no sbcs read has shown idle yet
  local int unsigned m_sba_undone;

  // Whether a system bus access has been triggered since the activation
  local bit m_sba_triggered;

  // Set once a read of dmstatus showed the hart reset, until the acknowledgement or the next reset
  local bit m_havereset_seen;

  // Set by a write of ackhavereset until a read of dmstatus shows the state after it
  local bit m_ack_unobserved;

  // The value of ndmreset_req_o at the last change of the pins
  local bit m_req_pin;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);

  // Class specific methods

  // Take an IR or DR scan of the TAP
  extern function void write_jtag(jtag_item item);

  // Take a DMI request accepted by the DTM
  extern function void write_dmi_req(jtag_dmi_item item);

  // Take a DMI access with its response
  extern function void write_dmi(jtag_dmi_item item);

  // Take a system bus access that sba_access_monitor inferred
  extern function void write_sba(sba_access_item item);

  // Take a request accepted on the device port
  extern function void write_hart_req(axi_mon_item item);

  // Take a transaction completed on the device port
  extern function void write_hart_txn(axi_mon_item item);

  // Take a change of the control and status pins, or their values at the reset release
  extern function void write_pins(riscv_debug_module_pins_item item);

  // Apply a DMI write of data to csr
  extern local function void apply_dmi_write(uvm_reg csr, uvm_reg_data_t data);

  // Apply a DMI write of data to dmcontrol (debug spec 0.13.2, 3.12.2)
  extern local function void apply_dmcontrol_write(uvm_reg_data_t data);

  // Return the expected value of a DMI read of csr from the state st, with the bits to check
  extern local function exp_data_t dmi_read_value(uvm_reg csr, riscv_debug_module_dm_state st);

  // Return the expected value of a DMI read of csr from the states in flight
  extern local function exp_data_t dmi_read_exp(uvm_reg csr);

  // Apply the effect of a write of the hart id hart at offset of the debug memory to the state st
  extern local function void apply_dev_write(riscv_debug_module_dm_state st, bit [11:0] offset,
                                             bit [19:0] hart);

  // Return the expected 64-bit word at the aligned offset of the debug memory from the state st
  extern local function exp_data_t dev_read_value(bit [11:0] offset,
                                                  riscv_debug_module_dm_state st);

  // Return the expected 64-bit word at the aligned offset from the states in flight
  extern local function exp_data_t dev_read_exp(bit [11:0] offset);

  // Return the expectation of one read from two of its possible values: every candidate of both,
  // and the bits that both check
  extern local function exp_data_t merge_exp(exp_data_t a, exp_data_t b);

  // Return e with the field f of a 32-bit register set to value and checked
  extern local function exp_data_t set_field(exp_data_t e, dv_base_reg_field f,
                                             uvm_reg_data_t value);

  // Return the check that a DMI read of csr makes, from its data rdata
  extern local function check_kind_e dmi_read_check(uvm_reg csr, uvm_reg_data_t rdata);

  // Note that the DTM accepted a DMI request that triggers a system bus access
  extern local function void trigger_sba();

  // Note a DMI read of sbcs that returned rdata: the first one that shows the block idle after a
  // trigger bounds the completion of the access (3.12.18)
  extern local function void note_sba_idle(uvm_reg csr, uvm_reg_data_t rdata);

  // Return the expected status pins from the state st
  extern local function pins_val_t pins_of(riscv_debug_module_dm_state st);

  // Publish the expected status pins, with prev the values they may still show while settling
  extern local function void publish_pins(bit settling, pins_val_t prev);

  // Publish an expectation of a read with its data
  extern local function void publish_read(riscv_debug_module_exp_item exp, exp_data_t e);
endclass : riscv_debug_module_predictor


function riscv_debug_module_predictor::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void riscv_debug_module_predictor::build_phase(uvm_phase phase);
  m_jtag_imp     = new("m_jtag_imp", this);
  m_dmi_req_imp  = new("m_dmi_req_imp", this);
  m_dmi_imp      = new("m_dmi_imp", this);
  m_sba_imp      = new("m_sba_imp", this);
  m_hart_req_imp = new("m_hart_req_imp", this);
  m_hart_txn_imp = new("m_hart_txn_imp", this);
  m_pins_imp     = new("m_pins_imp", this);
  m_exp_port     = new("m_exp_port", this);
  m_state        = riscv_debug_module_dm_state::type_id::create("m_state");
  m_state.reset(1'b0);
endfunction : build_phase

task riscv_debug_module_predictor::run_phase(uvm_phase phase);
  // A TAP reset selects IDCODE and clears the status of the DTM (6.1.2 and 6.1.4), the reset the
  // TAP starts in included
  m_dtm_csr = cfg.m_jtag_agent_cfg.jtag_dtm_ral.idcode;
  forever @(cfg.m_jtag_agent_cfg.in_reset) begin
    if (cfg.m_jtag_agent_cfg.in_reset) begin
      m_dtm_csr = cfg.m_jtag_agent_cfg.jtag_dtm_ral.idcode;
      m_dmistat = 2'b0;
    end
  end
endtask : run_phase

function void riscv_debug_module_predictor::write_jtag(jtag_item item);
  jtag_dtm_reg_block           dtm = cfg.m_jtag_agent_cfg.jtag_dtm_ral;
  riscv_debug_module_exp_item  exp;
  exp_data_t                   e;

  if (item.ir_len > 0) begin
    m_dtm_csr = dtm.default_map.get_reg_by_offset(item.ir);
    return;
  end
  if (m_dtm_csr == null) begin
    return;
  end
  if (m_dtm_csr == dtm.dmi) begin
    // A DMI scan returns the status of the previous operation, which stays until dmireset (6.1.5)
    bit [1:0] op = dv_base_reg_pkg::get_field_val(dtm.dmi.op, item.dout);

    if (op != 0) begin
      m_dmistat = op;
    end
    return;
  end
  e.candidates.push_back('0);
  e.mask = '0;
  exp = riscv_debug_module_exp_item::type_id::create("exp");
  case (m_dtm_csr.get_name())
    "idcode": begin
      e.candidates[0] = DmJtagIdcode;
      e.mask          = 32'hffff_ffff;
      exp.m_check     = ChkDtmIdcode;
    end
    "dtmcs": begin
      // The address width is the one the agent shifts in its DMI scans (6.1.4 and 6.1.5). The idle
      // hint is not documented, and table 1.2 gives no read value for the W1 fields, which the DTM
      // reads as 0.
      // TODO(#980, items 2 and 11): check idle once its value is documented, and the W1 read value.
      e = set_field(e, dtm.dtmcs.version, DtmcsVersion);
      e = set_field(e, dtm.dtmcs.abits, dtm.dmi.address.get_n_bits());
      e = set_field(e, dtm.dtmcs.dmistat, m_dmistat);
      e = set_field(e, dtm.dtmcs.dmireset, 0);
      e = set_field(e, dtm.dtmcs.dmihardreset, 0);
      e = set_field(e, dtm.dtmcs.zero0, 0);
      e = set_field(e, dtm.dtmcs.zero1, 0);
      exp.m_check = ChkDtmDtmcs;
      // The scan may also write dmireset or dmihardreset, which clear the status
      if (dv_base_reg_pkg::get_field_val(dtm.dtmcs.dmireset, item.dr) ||
          dv_base_reg_pkg::get_field_val(dtm.dtmcs.dmihardreset, item.dr)) begin
        m_dmistat = 2'b0;
      end
    end
    default: begin
      // BYPASS returns TDI one TCK later: a V2 check
      return;
    end
  endcase
  exp.m_kind    = ExpDtmRead;
  exp.m_name    = m_dtm_csr.get_name();
  exp.m_dtm     = item;
  exp.m_exp_ok  = 1'b1;
  exp.m_is_read = 1'b1;
  publish_read(exp, e);
endfunction : write_jtag

function void riscv_debug_module_predictor::write_dmi_req(jtag_dmi_item item);
  jtag_dmi_reg_block ral = cfg.jtag_dmi_ral;
  uvm_reg            csr = ral.default_map.get_reg_by_offset(item.addr);

  if (item.req_op == DmiOpWrite) begin
    if (csr != null) begin
      apply_dmi_write(csr, item.wdata);
    end
  end else if (item.req_op == DmiOpRead) begin
    // The read takes the register before its own effect: a read of sbdata0 triggers a system bus
    // read when sbreadondata is set (3.12.23)
    m_dmi_rd_exp[item] = dmi_read_exp(csr);
    if (csr == ral.sbdata0 && m_state.dmactive && m_state.sbreadondata) begin
      trigger_sba();
    end
  end
endfunction : write_dmi_req

function void riscv_debug_module_predictor::write_dmi(jtag_dmi_item item);
  uvm_reg                     csr = cfg.jtag_dmi_ral.default_map.get_reg_by_offset(item.addr);
  riscv_debug_module_exp_item exp = riscv_debug_module_exp_item::type_id::create("exp");

  exp.m_kind    = ExpDmi;
  exp.m_dmi     = item;
  exp.m_name    = (csr == null) ? $sformatf("DMI 0x%0h (unimplemented)", item.addr) :
                                  csr.get_name();
  exp.m_exp_ok  = 1'b1;
  exp.m_is_read = (item.req_op == DmiOpRead);
  exp.m_check   = exp.m_is_read ? dmi_read_check(csr, item.rdata) : ChkDmiWrite;
  if (exp.m_check == ChkDmiDmstatusAckedRead) begin
    m_ack_unobserved = 1'b0;
  end
  if (exp.m_check inside {ChkDmiDmstatusHaveresetRead, ChkDmiDmstatusStickyRead}) begin
    m_havereset_seen = 1'b1;
  end
  if (item.req_op == DmiOpWrite) begin
    // The write has completed: the state before it is no longer possible
    if (m_prev != null) begin
      m_prev = null;
      if (csr == cfg.jtag_dmi_ral.dmcontrol) begin
        publish_pins(1'b0, pins_of(m_state));
      end
    end
    m_exp_port.write(exp);
  end else begin
    exp_data_t e = dmi_read_exp(csr);

    if (m_dmi_rd_exp.exists(item)) begin
      e = merge_exp(m_dmi_rd_exp[item], e);
      m_dmi_rd_exp.delete(item);
    end
    publish_read(exp, e);
    if (item.rsp_op == DmiOpOk) begin
      note_sba_idle(csr, item.rdata);
    end
  end
endfunction : write_dmi

function void riscv_debug_module_predictor::write_sba(sba_access_item item);
  riscv_debug_module_exp_item exp   = riscv_debug_module_exp_item::type_id::create("exp");
  int unsigned                bytes = 1 << int'(item.size);
  int unsigned                lane  = item.addr % cfg.m_bus_bytes;
  bus_data_t                  bytes_mask = (bus_data_t'(1) << (8 * bytes)) - 1;

  // The access covers its bytes from its address, on the lanes of the address (debug spec 0.13.2,
  // 3.9 and table 3.7)
  exp.m_kind      = ExpSba;
  exp.m_check     = (item.bus_op == BusOpRead) ? ChkSbaRead : ChkSbaWrite;
  exp.m_sba       = item;
  exp.m_name      = $sformatf("SBA 0x%0h", item.addr);
  exp.m_exp_ok    = 1'b1;
  exp.m_is_read   = (item.bus_op == BusOpRead);
  exp.m_sba_addr  = item.addr;
  exp.m_sba_bytes = bytes;
  exp.m_sba_strb  = ((AxiMaxStrbWidth'(1) << bytes) - 1) << lane;
  exp.m_sba_wdata = (bus_data_t'(item.wdata[0]) & bytes_mask) << (8 * lane);
  if (m_sba_done_q.size() > 0) begin
    exp.m_done_time = m_sba_done_q.pop_front();
  end else begin
    // The item comes from the DMI read that this predictor takes next, at this time
    exp.m_done_time = $realtime;
    if (m_sba_undone > 0) begin
      m_sba_undone--;
    end
  end
  if (m_sba_trigger_q.size() > 0) begin
    exp.m_trigger_time = m_sba_trigger_q.pop_front();
  end else begin
    `uvm_error("sba", $sformatf("%0s inferred with no DMI request that triggers an access",
                                exp.convert2string()))
  end
  // A bus error is a bad address, or other, which an implementation may report for any error
  // (3.12.18)
  exp.m_sba_bus_errors.push_back(SbaErrBadAddr);
  exp.m_sba_bus_errors.push_back(SbaErrOther);
  m_exp_port.write(exp);
endfunction : write_sba

function void riscv_debug_module_predictor::write_hart_req(axi_mon_item item);
  if (item.get_dir() == AXI_READ) begin
    m_dev_rd_exp[item.get_id()].push_back(dev_read_exp(item.get_addr()[11:0]));
  end
endfunction : write_hart_req

function void riscv_debug_module_predictor::write_hart_txn(axi_mon_item item);
  // The module decodes the low 12 bits of the address, as the hart sequences stay in the 4 KiB map.
  // TODO(#980, item 15): the aperture at the block boundary is not settled.
  bit [11:0]                  offset = item.get_addr()[11:0];
  riscv_debug_module_exp_item exp    = riscv_debug_module_exp_item::type_id::create("exp");
  axi_mon_write_item          witem;

  exp.m_kind    = ExpDevAccess;
  exp.m_dev     = item;
  exp.m_name    = $sformatf("debug memory 0x%0h", offset);
  exp.m_exp_ok  = 1'b1;
  exp.m_is_read = (item.get_dir() == AXI_READ);
  if ($cast(witem, item)) begin
    // The hart writes its id, in the low bits of the word at the offset
    bus_data_t value = witem.m_wdata[0] >> (8 * (offset % cfg.m_bus_bytes));

    case (offset)
      HaltedOffset:   exp.m_check = ChkHaltedWrite;
      ResumingOffset: exp.m_check = ChkResumingWrite;
      default:        exp.m_check = ChkDevOther;
    endcase
    apply_dev_write(m_state, offset, value[19:0]);
    if (m_prev != null) begin
      apply_dev_write(m_prev, offset, value[19:0]);
    end
    m_exp_port.write(exp);
  end else begin
    exp_data_t e = dev_read_exp(offset);

    if (offset == RomOffset) begin
      exp.m_check = ChkRomHaltRead;
    end else if (offset == RomResumeOffset) begin
      exp.m_check = ChkRomResumeRead;
    end else if (offset >= RomOffset) begin
      exp.m_check = ChkRomOtherRead;
    end else if (offset >= FlagsOffset) begin
      exp.m_check = ChkFlagsRead;
    end else begin
      exp.m_check = ChkDevOther;
    end
    if (m_dev_rd_exp.exists(item.get_id()) && m_dev_rd_exp[item.get_id()].size() > 0) begin
      e = merge_exp(m_dev_rd_exp[item.get_id()].pop_front(), e);
    end
    publish_read(exp, e);
  end
endfunction : write_hart_txn

function void riscv_debug_module_predictor::write_pins(riscv_debug_module_pins_item item);
  if (item.m_reset_release) begin
    // The wrapper captures debug_en_i at this edge, and everything behind it has been reset. The
    // outputs show their reset values at this edge and the captured enable from the next one.
    // TODO(#980, item 6): the edge at which the wrapper captures the enable is an implementation
    // choice.
    pins_val_t in_reset = '{default: 1'b0};

    m_state.reset(item.pin(PinDebugEnI));
    m_prev = null;
    m_dmi_rd_exp.delete();
    m_dev_rd_exp.delete();
    m_sba_trigger_q.delete();
    m_sba_done_q.delete();
    m_sba_undone     = 0;
    m_sba_triggered  = 1'b0;
    m_havereset_seen = 1'b0;
    m_ack_unobserved = 1'b0;
    m_req_pin        = 1'b0;
    cfg.jtag_dmi_ral.reset();
    publish_pins(1'b1, in_reset);
    return;
  end
  // The module waits for the acknowledgement once its request is on the pin, and the
  // acknowledgement counts once the request is low, and the hart has then been reset.
  // TODO(#980, item 20): no specification says when the module learns of the reset, the predictor
  // takes the acknowledgement of the RTL.
  if (item.pin(PinNdmresetReqO) && !m_req_pin) begin
    m_state.ndmreset_pending = 1'b1;
    if (m_prev != null) begin
      m_prev.ndmreset_pending = 1'b1;
    end
  end
  m_req_pin = item.pin(PinNdmresetReqO);
  if (m_state.ndmreset_pending && item.pin(PinNdmresetAckI) && !item.pin(PinNdmresetReqO)) begin
    m_state.ndmreset_pending = 1'b0;
    m_state.havereset        = 1'b1;
    m_havereset_seen         = 1'b0;
    if (m_prev != null) begin
      m_prev.ndmreset_pending = 1'b0;
      m_prev.havereset        = 1'b1;
    end
  end
endfunction : write_pins

function void riscv_debug_module_predictor::apply_dmi_write(uvm_reg csr, uvm_reg_data_t data);
  jtag_dmi_reg_block ral = cfg.jtag_dmi_ral;

  if (csr == ral.dmcontrol) begin
    pins_val_t prev = pins_of(m_state);

    if (!$cast(m_prev, m_state.clone())) begin
      `uvm_fatal("dmi", "Failed to clone the state")
    end
    // The register model carries the write too, since a field write of a debugger step takes the
    // other fields from its mirror
    void'(csr.predict(.value(data), .kind(UVM_PREDICT_WRITE)));
    apply_dmcontrol_write(data);
    publish_pins(1'b1, prev);
    return;
  end
  // Every other register ignores writes while the module is inactive (3.12.2)
  if (!m_state.dmactive) begin
    return;
  end
  if (csr == ral.sbcs) begin
    // The writable fields of the System Bus Access block (3.12.18)
    // TODO(V2, riscv_debug_module_sba): sberror, sbbusyerror and the writes made while busy
    m_state.sbaccess        = dv_base_reg_pkg::get_field_val(ral.sbcs.sbaccess, data);
    m_state.sbreadonaddr    = dv_base_reg_pkg::get_field_val(ral.sbcs.sbreadonaddr, data);
    m_state.sbreadondata    = dv_base_reg_pkg::get_field_val(ral.sbcs.sbreadondata, data);
    m_state.sbautoincrement = dv_base_reg_pkg::get_field_val(ral.sbcs.sbautoincrement, data);
    return;
  end
  // A write of sbaddress0 triggers a read when sbreadonaddr is set, and a write of sbdata0 a
  // write (3.12.19 and 3.12.23)
  if (csr == ral.sbaddress0 && m_state.sbreadonaddr) begin
    trigger_sba();
  end
  if (csr == ral.sbdata0) begin
    trigger_sba();
  end
  // The data, program buffer, abstractauto and command registers: V2, with the abstract commands
endfunction : apply_dmi_write

function void riscv_debug_module_predictor::apply_dmcontrol_write(uvm_reg_data_t data);
  jtag_dmi_reg_dmcontrol dmcontrol = cfg.jtag_dmi_ral.dmcontrol;
  bit new_dmactive = dv_base_reg_pkg::get_field_val(dmcontrol.dmactive, data);
  bit new_ndmreset = dv_base_reg_pkg::get_field_val(dmcontrol.ndmreset, data);

  // An inactive module takes only dmactive, and the other fields keep their reset values
  if (!m_state.dmactive) begin
    m_state.dmactive = new_dmactive;
    return;
  end
  if (!new_dmactive) begin
    // TODO(V2, riscv_debug_module_dmactive): the registers of the model reset with the module
    m_state.dmactive = 1'b0;
    m_state.deactivate();
    m_sba_triggered  = 1'b0;
    return;
  end
  // TODO(#980, item 1): the width of hartsel is not documented. The vendored module implements no
  // hartsel bit for its single hart, so hartsel reads 0 and dmstatus never reports a nonexistent
  // hart.
  m_state.haltreq = dv_base_reg_pkg::get_field_val(dmcontrol.haltreq, data);
  if (new_ndmreset && !m_state.ndmreset) begin
    // The reset reaches the hart, which then runs and is not resuming. 0.13.2 keeps a halted hart
    // halted across a system reset, 1.0 lets it run (3.2), and Mocha takes 1.0. The module waits
    // for the acknowledgement once the request is on the pin (write_pins).
    m_state.halted         = 1'b0;
    m_state.resumeack      = 1'b0;
    m_state.resume_pending = 1'b0;
  end
  m_state.ndmreset = new_ndmreset;
  if (dv_base_reg_pkg::get_field_val(dmcontrol.resumereq, data)) begin
    // The hart resumes once if it is halted at the write, and the write clears the acknowledgement
    // (3.5). The request is ignored while a halt request is set (3.12.2), the acknowledgement
    // included.
    if (!m_state.haltreq) begin
      m_state.resumeack = 1'b0;
    end
    if (m_state.halted && !m_state.haltreq) begin
      m_state.resumereq      = 1'b1;
      m_state.resume_pending = 1'b1;
    end
  end
  if (dv_base_reg_pkg::get_field_val(dmcontrol.ackhavereset, data)) begin
    m_state.havereset = 1'b0;
    m_ack_unobserved  = 1'b1;
    m_havereset_seen  = 1'b0;
  end
endfunction : apply_dmcontrol_write

function riscv_debug_module_predictor::exp_data_t riscv_debug_module_predictor::dmi_read_value(
    uvm_reg csr, riscv_debug_module_dm_state st);
  jtag_dmi_reg_block ral = cfg.jtag_dmi_ral;
  exp_data_t         e;

  e.candidates.push_back('0);
  e.mask = 32'hffff_ffff;
  // An unimplemented register reads 0 (3.12)
  if (csr == null) begin
    return e;
  end
  if (csr == ral.dmcontrol) begin
    // haltreq and the reserved bits read 0 (3.12.2 and table 1.2). Table 1.2 gives no read value
    // for the W1 fields: resumereq is not checked, and the others read 0 as in the module.
    // TODO(#980, item 11): check resumereq once its read value is documented.
    e.mask &= ~ral.dmcontrol.resumereq.get_field_mask();
    e = set_field(e, ral.dmcontrol.dmactive, st.dmactive);
    e = set_field(e, ral.dmcontrol.ndmreset, st.ndmreset);
    e = set_field(e, ral.dmcontrol.hartsello, st.hartsel[9:0]);
    e = set_field(e, ral.dmcontrol.hartselhi, st.hartsel[19:10]);
    e = set_field(e, ral.dmcontrol.hasel, 0);
    e = set_field(e, ral.dmcontrol.hartreset, 0);
    return e;
  end
  if (csr == ral.dmstatus) begin
    jtag_dmi_reg_dmstatus dmstatus = ral.dmstatus;

    // 3.12.1, with the implementation choices of debug-system.md: no authentication, no
    // halt-on-reset, no configuration string, no implicit ebreak, no unavailable hart
    e = set_field(e, dmstatus.version, DmstatusVersion);
    e = set_field(e, dmstatus.authenticated, 1);
    e = set_field(e, dmstatus.anyhalted, st.halted);
    e = set_field(e, dmstatus.allhalted, st.halted);
    e = set_field(e, dmstatus.anyrunning, !st.halted);
    e = set_field(e, dmstatus.allrunning, !st.halted);
    e = set_field(e, dmstatus.anynonexistent, st.hartsel != 0);
    e = set_field(e, dmstatus.allnonexistent, st.hartsel != 0);
    e = set_field(e, dmstatus.anyresumeack, st.resumeack);
    e = set_field(e, dmstatus.allresumeack, st.resumeack);
    e = set_field(e, dmstatus.anyhavereset, st.havereset);
    e = set_field(e, dmstatus.allhavereset, st.havereset);
    return e;
  end
  if (csr == ral.hartinfo) begin
    e.candidates[0] = DmHartInfo;
    return e;
  end
  if (csr == ral.abstractcs) begin
    // TODO(V2, riscv_debug_module_abstract_cmd): busy and cmderr follow the abstract commands
    e = set_field(e, ral.abstractcs.datacount, NumDataWords);
    e = set_field(e, ral.abstractcs.progbufsize, NumProgBufWords);
    return e;
  end
  if (csr == ral.sbcs) begin
    // 3.12.18: the presets of the System Bus Access block, its writable fields, no error and the
    // reserved bits at 0. The busy flag depends on the timing of the access, so it is not checked.
    // TODO(V2, riscv_debug_module_sba): sberror and sbbusyerror.
    e.mask &= ~ral.sbcs.sbbusy.get_field_mask();
    e = set_field(e, ral.sbcs.sbversion, 1);
    e = set_field(e, ral.sbcs.sbasize, cfg.m_sba_addr_bits);
    // TODO(#980, item 7): which sizes the module supports is an implementation choice (env cfg).
    e = set_field(e, ral.sbcs.sbaccess8, cfg.m_bus_bytes >= 1);
    e = set_field(e, ral.sbcs.sbaccess16, cfg.m_bus_bytes >= 2);
    e = set_field(e, ral.sbcs.sbaccess32, cfg.m_bus_bytes >= 4);
    e = set_field(e, ral.sbcs.sbaccess64, cfg.m_bus_bytes >= 8);
    e = set_field(e, ral.sbcs.sbaccess128, cfg.m_bus_bytes >= 16);
    e = set_field(e, ral.sbcs.sbaccess, st.sbaccess);
    e = set_field(e, ral.sbcs.sbreadonaddr, st.sbreadonaddr);
    e = set_field(e, ral.sbcs.sbreadondata, st.sbreadondata);
    e = set_field(e, ral.sbcs.sbautoincrement, st.sbautoincrement);
    e = set_field(e, ral.sbcs.sberror, 0);
    e = set_field(e, ral.sbcs.sbbusyerror, 0);
    return e;
  end
  // The other implemented registers (haltsum, command, abstractauto, the data and program buffer
  // registers, sbaddress0 and sbdata0) are not checked: the V2 tests that read them bring their
  // expectations. The data of a system bus read, which sbdata0 returns, is checked against the
  // bus by the scoreboard.
  e.mask = '0;
  return e;
endfunction : dmi_read_value

function riscv_debug_module_predictor::exp_data_t riscv_debug_module_predictor::dmi_read_exp(
    uvm_reg csr);
  exp_data_t e = dmi_read_value(csr, m_state);

  if (m_prev != null) begin
    e = merge_exp(dmi_read_value(csr, m_prev), e);
  end
  return e;
endfunction : dmi_read_exp

function void riscv_debug_module_predictor::apply_dev_write(riscv_debug_module_dm_state st,
                                                            bit [11:0] offset, bit [19:0] hart);
  // The flag words name the hart that writes them. The single hart is hart 0.
  case (offset)
    HaltedOffset: begin
      if (hart == 0) begin
        st.halted = 1'b1;
      end
    end
    ResumingOffset: begin
      if (hart == 0) begin
        st.halted         = 1'b0;
        st.resumeack      = 1'b1;
        st.resume_pending = 1'b0;
        st.resumereq      = 1'b0;
      end
    end
    default: begin
      // GOING, EXCEPTION, the mode flags and the data registers: V2, with the abstract commands
    end
  endcase
endfunction : apply_dev_write

function riscv_debug_module_predictor::exp_data_t riscv_debug_module_predictor::dev_read_value(
    bit [11:0] offset, riscv_debug_module_dm_state st);
  bit [11:0] woff = {offset[11:3], 3'b0};
  exp_data_t e;

  e.candidates.push_back('0);
  e.mask = 64'hffff_ffff_ffff_ffff;
  if (woff >= RomOffset) begin
    int unsigned idx = (woff - RomOffset) >> 3;

    // TODO(#980, item 5): the ROM is shorter than its region, and the words past the image are not
    // documented
    if (idx < cfg.m_rom_image.size()) begin
      e.candidates[0] = cfg.m_rom_image[idx];
    end else begin
      e.mask = '0;
    end
  end else if (woff >= FlagsOffset) begin
    // One byte per hart, hart 0 first, with the go, resume and mode flags of debug_rom.S. No
    // abstract command runs at V1, so the go flag stays clear; the mode flag is set by the hart
    // (V2, with the abstract commands).
    // TODO(#980, item 8): the other bits of the byte and the bytes of the harts that do not exist
    // are not documented
    e.mask = '0;
    if (woff == FlagsOffset) begin
      e.candidates[0][FlagResume] = st.resume_pending;
      e.mask[FlagGo]              = 1'b1;
      e.mask[FlagResume]          = 1'b1;
    end
  end else begin
    // The data and program buffer words, WHERETO and the command words: V2, with the abstract
    // commands. The flag words and the unused region have no documented read value.
    // TODO(#980, item 5): the read value of the flag words and of the unused region.
    e.mask = '0;
  end
  return e;
endfunction : dev_read_value

function riscv_debug_module_predictor::exp_data_t riscv_debug_module_predictor::dev_read_exp(
    bit [11:0] offset);
  exp_data_t e = dev_read_value(offset, m_state);

  if (m_prev != null) begin
    e = merge_exp(dev_read_value(offset, m_prev), e);
  end
  return e;
endfunction : dev_read_exp

function riscv_debug_module_predictor::exp_data_t riscv_debug_module_predictor::merge_exp(
    exp_data_t a, exp_data_t b);
  exp_data_t e;

  e.mask  = a.mask & b.mask;
  e.candidates = b.candidates;
  foreach (a.candidates[i]) begin
    bit seen = 1'b0;

    foreach (e.candidates[j]) begin
      seen |= ((a.candidates[i] & e.mask) == (e.candidates[j] & e.mask));
    end
    if (!seen) begin
      e.candidates.push_back(a.candidates[i]);
    end
  end
  return e;
endfunction : merge_exp

function riscv_debug_module_predictor::exp_data_t riscv_debug_module_predictor::set_field(
    exp_data_t e, dv_base_reg_field f, uvm_reg_data_t value);
  bus_data_t fmask = f.get_field_mask();
  bus_data_t fval  = (bus_data_t'(value) << f.get_lsb_pos()) & fmask;

  foreach (e.candidates[i]) begin
    e.candidates[i] = (e.candidates[i] & ~fmask) | fval;
  end
  e.mask |= fmask;
  return e;
endfunction : set_field

function check_kind_e riscv_debug_module_predictor::dmi_read_check(uvm_reg csr,
                                                                   uvm_reg_data_t rdata);
  jtag_dmi_reg_block ral = cfg.jtag_dmi_ral;

  if (csr == ral.dmcontrol) begin
    return ChkDmiDmcontrolRead;
  end
  if (csr == ral.dmstatus) begin
    if (m_state.ndmreset_pending) begin
      return ChkDmiDmstatusPendingRead;
    end
    if (m_state.havereset) begin
      return m_havereset_seen ? ChkDmiDmstatusStickyRead : ChkDmiDmstatusHaveresetRead;
    end
    if (m_ack_unobserved) begin
      return ChkDmiDmstatusAckedRead;
    end
    if (m_state.halted && !m_state.haltreq && !m_state.resumereq && !m_state.resume_pending) begin
      return ChkDmiDmstatusHaltedRead;
    end
    return ChkDmiDmstatusRead;
  end
  if (csr == ral.hartinfo) begin
    return ChkDmiHartinfoRead;
  end
  if (csr == ral.abstractcs) begin
    return ChkDmiAbstractcsRead;
  end
  if (csr == ral.sbcs) begin
    if (!m_sba_triggered) begin
      return ChkDmiSbcsResetRead;
    end
    if (m_sba_undone == 0) begin
      return ChkDmiSbcsIdleRead;
    end
    return dv_base_reg_pkg::get_field_val(ral.sbcs.sbbusy, rdata) ? ChkDmiSbcsBusyRead :
                                                                     ChkDmiSbcsDoneRead;
  end
  return ChkDmiOtherRead;
endfunction : dmi_read_check

function void riscv_debug_module_predictor::trigger_sba();
  m_sba_trigger_q.push_back($realtime);
  m_sba_undone++;
  m_sba_triggered = 1'b1;
endfunction : trigger_sba

function void riscv_debug_module_predictor::note_sba_idle(uvm_reg csr, uvm_reg_data_t rdata);
  if (csr != cfg.jtag_dmi_ral.sbcs || m_sba_undone == 0) begin
    return;
  end
  if (!dv_base_reg_pkg::get_field_val(cfg.jtag_dmi_ral.sbcs.sbbusy, rdata)) begin
    // TODO(V2): the DTM captured this value at Capture-DR, one scan before the DMI item: V2
    // takes that time as the bound.
    m_sba_done_q.push_back($realtime);
    m_sba_undone--;
  end
endfunction : note_sba_idle

function pins_val_t riscv_debug_module_predictor::pins_of(riscv_debug_module_dm_state st);
  // The halt request reaches the hart while the module is active and selects it (3.12.2), the
  // reset request follows ndmreset, and the enable output the captured enable
  return '{debug_req:    st.dmactive && st.haltreq && (st.hartsel == 0),
           ndmreset_req: st.ndmreset,
           debug_en_o:   st.debug_en};
endfunction : pins_of

function void riscv_debug_module_predictor::publish_pins(bit settling, pins_val_t prev);
  riscv_debug_module_exp_item exp = riscv_debug_module_exp_item::type_id::create("exp");

  exp.m_kind      = ExpPins;
  exp.m_name      = "pins";
  exp.m_pins      = pins_of(m_state);
  exp.m_pins_prev = prev;
  exp.m_settling  = settling;
  m_exp_port.write(exp);
endfunction : publish_pins

function void riscv_debug_module_predictor::publish_read(riscv_debug_module_exp_item exp,
                                                         exp_data_t e);
  exp.m_candidates = e.candidates;
  exp.m_mask  = e.mask;
  m_exp_port.write(exp);
endfunction : publish_read
