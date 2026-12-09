// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// UVM agent to connect a CVA6 simulation to TestRIG. TestRIG provides instructions as DII (direct
// instruction injection) packets and the simulation returns the results of retired instructions as
// RVFI (RISC-V formal interface) packets. The agent talks to TestRIG over a socket through the DPI
// code in dpi/.
//
// The driver (cva6_testrig_dii_driver) handles every DII packet: instructions, and commands such as
// reset. The agent uses cva6_rvfi_monitor to gather retired instructions from RVFI and sends them
// back to TestRIG.
//
// TestRIG runs multiple tests against a single simulator session. It issues a reset command between
// tests and expects one RVFI packet for each instruction issued via DII. The testbench only reports
// instructions whose DII ID lies within the test, so the padding the core fetches past the end of
// a test never reaches TestRIG.

class cva6_testrig_agent extends uvm_agent;
  `uvm_component_utils(cva6_testrig_agent)

  cva6_rvfi_monitor rvfi_monitor;
  cva6_testrig_dii_driver dii_driver;
  virtual clk_rst_if clk_vif;
  chandle testrig_conn;

  uvm_tlm_analysis_fifo #(cva6_rvfi_seq_item) rvfi_port;

  function new(string name="", uvm_component parent=null);
    super.new(name, parent);

    rvfi_port = new("rvfi_port", this);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);

    testrig_conn = testrig_create();

    rvfi_monitor = cva6_rvfi_monitor::type_id::create("rvfi_monitor", this);
    dii_driver = cva6_testrig_dii_driver::type_id::create("dii_driver", this);

    if (!uvm_config_db#(virtual clk_rst_if)::get(this, "*", "clk_if", clk_vif)) begin
      `uvm_fatal(`gfn, "clk_if must be provided");
    end

    uvm_config_db#(chandle)::set(this, "*", "testrig_conn", testrig_conn);
  endfunction : build_phase

  virtual function void connect_phase(uvm_phase phase);
    rvfi_monitor.item_collected_port.connect(rvfi_port.analysis_export);
  endfunction : connect_phase

  virtual task run_phase(uvm_phase phase);
    fork
      watch_for_reset();
      process_rvfi();
    join
  endtask : run_phase

  // TestRIG expects a halt packet each time the core is reset.
  task watch_for_reset();
    clk_vif.wait_for_reset();

    forever begin
      @(negedge clk_vif.rst_n);
      `uvm_info(`gfn, "Seen reset, sending RVFI halt", UVM_HIGH);
      testrig_send_rvfi_halt(testrig_conn);
    end
  endtask : watch_for_reset

  function testrig_rvfi_exec_pkt_t exec_pkt_from_rvfi(cva6_rvfi_seq_item seq_item);
    return '{
      rvfi_intr: seq_item.intr,
      rvfi_halt: 8'b0,
      rvfi_trap: seq_item.trap,

      rvfi_rd_addr:   seq_item.rd_addr,
      rvfi_rs2_addr:  seq_item.rs2_addr,
      rvfi_rs1_addr:  seq_item.rs1_addr,
      rvfi_mem_wmask: seq_item.mem_wmask,
      rvfi_mem_rmask: seq_item.mem_rmask,
      rvfi_mem_wdata: seq_item.mem_wdata,
      rvfi_mem_rdata: seq_item.mem_rdata,
      rvfi_mem_addr:  seq_item.mem_addr,

      rvfi_rd_wdata: seq_item.rd_wdata,
      rvfi_rs2_data: seq_item.rs2_data,
      rvfi_rs1_data: seq_item.rs1_data,
      rvfi_insn:     seq_item.insn,
      rvfi_pc_wdata: seq_item.pc_wdata,
      rvfi_pc_rdata: seq_item.pc,
      rvfi_order:    seq_item.dii_id
    };
  endfunction : exec_pkt_from_rvfi

  task process_rvfi();
    cva6_rvfi_seq_item rvfi_instr;

    forever begin
      rvfi_port.get(rvfi_instr);
      testrig_send_exec_pkt(testrig_conn, exec_pkt_from_rvfi(rvfi_instr));
    end
  endtask : process_rvfi
endclass : cva6_testrig_agent
