// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// This driver is a plain uvm_component rather than a uvm_driver because it has no need for the
// sequence functionality. It's being controlled directly by DII packets from TestRIG. This is all
// handled internally to the class rather than using an external sequencer to feed in the packets.
class cva6_testrig_dii_driver extends uvm_component;
  `uvm_component_utils(cva6_testrig_dii_driver)
  `uvm_component_new

  typedef enum logic [7:0] {
    DII_CMD_RST = 0,
    DII_CMD_INSN = 1,
    DII_CMD_SET_VER = 8'h76,
    DII_CMD_INTR_REQ = 8'h69,
    DII_CMD_INTR_BAR = 8'h49
  } dii_cmd_e;

  // Cycles without a retired instruction before the core is considered hung. After each reset the
  // first load waits for the memory to initialise its tags, which takes about 16k cycles.
  localparam int unsigned RETIRE_TIMEOUT_CYCLES = 100_000;

  virtual cva6_dii_intf dii_vif;
  virtual clk_rst_if clk_vif;
  chandle testrig_conn;

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);

    if (!uvm_config_db#(virtual clk_rst_if)::get(this, "*", "clk_if", clk_vif)) begin
      `uvm_fatal(`gfn, "clk_if must be provided");
    end

    if (!uvm_config_db#(chandle)::get(this, "*", "testrig_conn", testrig_conn)) begin
      `uvm_fatal(`gfn, "testrig_conn must be provided");
    end

    if (!uvm_config_db#(virtual cva6_dii_intf)::get(this, "*", "dii_if", dii_vif)) begin
      `uvm_fatal(`gfn, "dii_if must be provided");
    end
  endfunction : build_phase

  // Runs until TestRIG closes its connection, which it does once all of its tests have run.
  task run_phase(uvm_phase phase);
    bit [31:0] dii_insn;
    bit [15:0] dii_time;
    bit [7:0]  dii_cmd;

    super.run_phase(phase);
    phase.raise_objection(this);

    clk_vif.wait_for_reset();
    @clk_vif.cb;

    forever begin
      `uvm_info(`gfn, "Waiting for next DII packet", UVM_HIGH)

      if (!testrig_get_next_instruction(testrig_conn, dii_insn, dii_time, dii_cmd)) begin
        if (testrig_connection_closed(testrig_conn)) break;
        continue;
      end

      `uvm_info(`gfn, $sformatf("Receive a DII packet %x %x %x", dii_insn, dii_time, dii_cmd),
        UVM_HIGH);

      if (dii_cmd == DII_CMD_RST) begin
        `uvm_info(`gfn, "Received reset command, waiting for the test instructions to retire",
          UVM_HIGH);
        wait_for_retirement();
        repeat (2) @(posedge dii_vif.clk);

        `uvm_info(`gfn, "Performing reset", UVM_HIGH);
        clk_vif.apply_reset(.reset_width_clks(2));
        dii_vif.clear();
      end
      if (dii_cmd == DII_CMD_SET_VER) begin
        `uvm_info(`gfn, "DII set version command not supported, ignoring", UVM_MEDIUM);
        // TODO(lowRISC/mocha#917): implement version setting for RVFI-DII version 2 traces
      end
      if (dii_cmd == DII_CMD_INTR_REQ) begin
        `uvm_error(`gfn, $sformatf("DII interrupt requests are not supported (MIP[%0d])",
          dii_insn))
      end
      if (dii_cmd == DII_CMD_INTR_BAR) begin
        `uvm_info(`gfn, "Interrupt barrier, injecting NOP", UVM_HIGH);
        dii_vif.push_instr(dii_vif.PADDING_INSTR);
      end
      if (dii_cmd == DII_CMD_INSN) begin
        `uvm_info(`gfn, $sformatf("Injecting instruction %x", dii_insn), UVM_HIGH);
        dii_vif.push_instr(dii_insn);
      end
    end

    `uvm_info(`gfn, "TestRIG closed the connection", UVM_LOW)
    phase.drop_objection(this);
  endtask : run_phase

  // Waits until every instruction of the current test has retired, and fails if the core stops
  // retiring for RETIRE_TIMEOUT_CYCLES.
  task wait_for_retirement();
    int unsigned last_retired = dii_vif.num_retired;
    int unsigned stalled_cycles = 0;

    while (dii_vif.num_retired < dii_vif.num_insns) begin
      @(posedge dii_vif.clk);
      if (dii_vif.num_retired != last_retired) begin
        last_retired = dii_vif.num_retired;
        stalled_cycles = 0;
      end else if (++stalled_cycles == RETIRE_TIMEOUT_CYCLES) begin
        `uvm_fatal(`gfn, $sformatf(
          "No instruction retired for %0d cycles: %0d of %0d test instructions retired",
          RETIRE_TIMEOUT_CYCLES, dii_vif.num_retired, dii_vif.num_insns))
      end
    end
  endtask : wait_for_retirement
endclass
