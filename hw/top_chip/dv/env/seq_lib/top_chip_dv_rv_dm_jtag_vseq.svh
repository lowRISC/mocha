// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Virtual sequence for the chip-level JTAG debug test
//
// The JTAG agent acts as a debugger on the TAP of the debug module. It reads IDCODE and dtmcs, sets
// dmactive and checks through dmcontrol, dmstatus, hartinfo and abstractcs that the debug module
// has one hart, running. SW meanwhile spins with jtag_gpr_value in t6. The agent halts the hart,
// reads t6 through an abstract command, writes the complement into it and resumes the hart, and
// only that complement lets SW leave its loop and pass.
class top_chip_dv_rv_dm_jtag_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_rv_dm_jtag_vseq)

  // Value written to the jtag_gpr_value SW symbol, which SW holds in t6
  protected rand bit [63:0] gpr_value;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Methods extending base methods from top_chip_dv_base_vseq
  extern virtual task dut_init(string reset_kind = "HARD");

  // Class specific methods

  // Reset the TAP, then check IDCODE and that dtmcs describes the DMI the agent shifts
  extern local task check_dtm();

  // Set dmactive, then check that the debug module has a single hart, running
  extern local task check_dm(jtag_rv_debugger debugger);

  // Halt the hart, read t6 and check it holds gpr_value, write ~gpr_value into it and resume
  extern local task debug_hart(jtag_rv_debugger debugger);

  // Read or write t6 through an access register abstract command, 64 bits wide
  //
  //    debugger: The debugger whose RAL carries the command
  //    write:    0 to read t6 into data0 and data1, 1 to write data0 and data1 into t6
  extern local task access_t6(jtag_rv_debugger debugger, bit write);
endclass : top_chip_dv_rv_dm_jtag_vseq


function top_chip_dv_rv_dm_jtag_vseq::new(string name = "");
  super.new(name);
endfunction : new

task top_chip_dv_rv_dm_jtag_vseq::body();
  jtag_rv_debugger debugger = jtag_rv_debugger::type_id::create("debugger");

  super.body();
  debugger.set_cfg(cfg.m_jtag_agent_cfg);
  debugger.set_ral(cfg.jtag_dmi_ral);

  // SW logs this test's only DV message just before it loads t6 and spins
  `DV_SPINWAIT(@(cfg.sw_logger_vif.printed_log_event);,
               "SW never logged that it waits for the debugger")

  check_dtm();
  check_dm(debugger);
  debug_hart(debugger);
endtask : body

task top_chip_dv_rv_dm_jtag_vseq::dut_init(string reset_kind = "HARD");
  bit [7:0] bytes[] = new[8];

  super.dut_init(reset_kind);

  foreach (bytes[i]) begin
    bytes[i] = gpr_value[i * 8 +: 8];
  end
  sw_symbol_backdoor_overwrite("jtag_gpr_value", bytes);
endtask : dut_init

task top_chip_dv_rv_dm_jtag_vseq::check_dtm();
  jtag_dtm_reg_block dtm = cfg.m_jtag_agent_cfg.jtag_dtm_ral;
  uvm_reg_data_t     data;

  // trst_n rises with a nonblocking assignment, and the driver returns unsent any item it starts
  // while trst_n is low, so let one TCK period pass first
  cfg.m_jtag_agent_cfg.vif.do_trst_n();
  cfg.m_jtag_agent_cfg.vif.wait_tck(1);

  csr_rd(.ptr(dtm.idcode), .value(data));
  `DV_CHECK_EQ(data, DM_JTAG_IDCODE, "IDCODE of the debug module TAP")

  csr_rd(.ptr(dtm.dtmcs), .value(data));
  `DV_CHECK_EQ(get_field_val(dtm.dtmcs.version, data), 1, "dtmcs.version is not 0.13")
  `DV_CHECK_EQ(get_field_val(dtm.dtmcs.abits, data), dtm.dmi.address.get_n_bits(),
               "dtmcs.abits differs from the DMI address width the agent shifts")
  `DV_CHECK_EQ(get_field_val(dtm.dtmcs.dmistat, data), 0, "dtmcs.dmistat")
endtask : check_dtm

task top_chip_dv_rv_dm_jtag_vseq::check_dm(jtag_rv_debugger debugger);
  jtag_dmi_reg_block dmi = cfg.jtag_dmi_ral;
  uvm_reg_data_t     data;
  uvm_reg_data_t     datacount;

  debugger.set_dmactive(1'b1);
  `DV_SPINWAIT(
      do begin
        csr_rd(.ptr(dmi.dmcontrol), .value(data));
      end while (get_field_val(dmi.dmcontrol.dmactive, data) == 0);,
      "dmcontrol.dmactive never read back as 1")

  // Select hart 1. Either hartsel cannot hold 1, or dmstatus must report hart 1 nonexistent.
  data = '0;
  data = get_csr_val_with_updated_field(dmi.dmcontrol.dmactive, data, 1'b1);
  data = get_csr_val_with_updated_field(dmi.dmcontrol.hartsello, data, 1);
  csr_wr(.ptr(dmi.dmcontrol), .value(data));
  csr_rd(.ptr(dmi.dmcontrol), .value(data));
  if (get_field_val(dmi.dmcontrol.hartsello, data) == 1) begin
    csr_rd(.ptr(dmi.dmstatus), .value(data));
    `DV_CHECK_EQ(get_field_val(dmi.dmstatus.allnonexistent, data), 1,
                 "dmstatus.allnonexistent with hart 1 selected")
  end

  // Select hart 0 again
  data = get_csr_val_with_updated_field(dmi.dmcontrol.dmactive, '0, 1'b1);
  csr_wr(.ptr(dmi.dmcontrol), .value(data));
  csr_rd(.ptr(dmi.dmstatus), .value(data));
  `DV_CHECK_EQ(get_field_val(dmi.dmstatus.version, data), 2, "dmstatus.version is not 0.13")
  `DV_CHECK_EQ(get_field_val(dmi.dmstatus.authenticated, data), 1, "dmstatus.authenticated")
  `DV_CHECK_EQ(get_field_val(dmi.dmstatus.anynonexistent, data), 0, "dmstatus.anynonexistent")
  `DV_CHECK_EQ(get_field_val(dmi.dmstatus.anyunavail, data), 0, "dmstatus.anyunavail")
  `DV_CHECK_EQ(get_field_val(dmi.dmstatus.allrunning, data), 1, "dmstatus.allrunning")
  `DV_CHECK_EQ(get_field_val(dmi.dmstatus.anyhalted, data), 0, "dmstatus.anyhalted")

  // Whatever havereset says after the reset, acknowledging it must clear it
  csr_wr(.ptr(dmi.dmcontrol.ackhavereset), .value(1'b1));
  csr_rd(.ptr(dmi.dmstatus), .value(data));
  `DV_CHECK_EQ(get_field_val(dmi.dmstatus.anyhavereset, data), 0,
               "dmstatus.anyhavereset after ackhavereset")
  `DV_CHECK_EQ(get_field_val(dmi.dmstatus.allhavereset, data), 0,
               "dmstatus.allhavereset after ackhavereset")

  // A 64-bit register transfer needs data0 and data1. The hart reaches the data registers through
  // memory, as many words as there are data registers.
  csr_rd(.ptr(dmi.abstractcs), .value(data));
  datacount = get_field_val(dmi.abstractcs.datacount, data);
  `DV_CHECK_GE(datacount, 2, "abstractcs.datacount")
  csr_rd(.ptr(dmi.hartinfo), .value(data));
  `DV_CHECK_EQ(get_field_val(dmi.hartinfo.dataaccess, data), 1, "hartinfo.dataaccess")
  `DV_CHECK_EQ(get_field_val(dmi.hartinfo.datasize, data), datacount, "hartinfo.datasize")
endtask : check_dm

task top_chip_dv_rv_dm_jtag_vseq::debug_hart(jtag_rv_debugger debugger);
  jtag_dmi_reg_block dmi = cfg.jtag_dmi_ral;
  uvm_reg_data_t     data;
  bit [63:0]         t6;

  `uvm_info(`gfn, "Halting the hart", UVM_LOW)
  debugger.set_haltreq(1'b1);
  debugger.wait_cpu_halted();
  debugger.set_haltreq(1'b0);
  csr_rd(.ptr(dmi.dmstatus), .value(data));
  `DV_CHECK_EQ(get_field_val(dmi.dmstatus.anyrunning, data), 0, "dmstatus.anyrunning when halted")
  `DV_CHECK_EQ(get_field_val(dmi.dmstatus.allrunning, data), 0, "dmstatus.allrunning when halted")

  access_t6(debugger, 1'b0);
  csr_rd(.ptr(dmi.abstractdata[0]), .value(data));
  t6[31:0] = data[31:0];
  csr_rd(.ptr(dmi.abstractdata[1]), .value(data));
  t6[63:32] = data[31:0];
  `DV_CHECK_EQ(t6, gpr_value, "t6 read through the abstract command")

  csr_wr(.ptr(dmi.abstractdata[0]), .value(~gpr_value[31:0]));
  csr_wr(.ptr(dmi.abstractdata[1]), .value(~gpr_value[63:32]));
  access_t6(debugger, 1'b1);

  // SW can only pass once the hart runs again with the complement in t6
  `DV_CHECK_EQ(cfg.sw_test_status_vif.sw_test_status, SwTestStatusInTest,
               "SW status before the debugger resumes the hart")
  `uvm_info(`gfn, "Resuming the hart", UVM_LOW)
  debugger.set_resumereq(1'b1);
  debugger.wait_cpu_resumed();
  csr_rd(.ptr(dmi.dmstatus), .value(data));
  `DV_CHECK_EQ(get_field_val(dmi.dmstatus.allresumeack, data), 1, "dmstatus.allresumeack")
  debugger.set_resumereq(1'b0);
endtask : debug_hart

task top_chip_dv_rv_dm_jtag_vseq::access_t6(jtag_rv_debugger debugger, bit write);
  jtag_dmi_reg_block        dmi = cfg.jtag_dmi_ral;
  abstract_cmd_reg_access_t cmd = '0;
  abstract_cmd_err_e        status;
  uvm_reg_data_t            data;

  cmd.aarsize  = 3;
  cmd.transfer = 1'b1;
  cmd.write    = write;
  cmd.regno    = RvCoreCsrGprT6;
  data = get_csr_val_with_updated_field(dmi.command.cmdtype, '0, AbstractCmdRegAccess);
  data = get_csr_val_with_updated_field(dmi.command.control, data, cmd);
  csr_wr(.ptr(dmi.command), .value(data));
  debugger.abstract_cmd_busy_wait(.status(status));
  `DV_CHECK_EQ(status, AbstractCmdErrNone,
               $sformatf("abstractcs.cmderr after the command to %0s t6", write ? "write" : "read"))
endtask : access_t6
