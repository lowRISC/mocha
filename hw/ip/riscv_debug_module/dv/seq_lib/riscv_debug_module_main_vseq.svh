// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// A debug session: the debugger, the hart and the system run at once and meet only through the
// debug module. The debugger reads the DTM and DMI registers, acknowledges the reset of the hart,
// halts and resumes it as many times as the knobs say, writes words through the system bus and
// reads them and other words back, and requests non-debug module resets. The hart answers each
// halt and resume request as the debug ROM does, and the system acknowledges each reset request.
//
// m_seq_cfg holds the knobs of the run, which the test hands over before the sequence starts.
class riscv_debug_module_main_vseq extends riscv_debug_module_base_vseq;
  `uvm_object_utils(riscv_debug_module_main_vseq)

  // Knobs of the run, set by the test
  riscv_debug_module_seq_cfg m_seq_cfg;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods

  // Create the debugger of the session, on the JTAG agent and the DMI register model
  extern protected function jtag_rv_debugger create_debugger();

  // Run the steps of the debugger, in order
  extern protected task debugger_thread(jtag_rv_debugger debugger, uvm_event released_read);

  // Answer each halt and resume request as the hart
  extern protected task hart_thread();

  // Acknowledge each reset request as the system
  extern protected task system_thread(uvm_event released_read);

  // Run one debugger step, randomized by the caller
  extern protected task run_step(riscv_debug_module_debugger_base_seq step,
                                 jtag_rv_debugger debugger);

  // Run one system bus round: a write at addr, a read of it and a read of other bytes
  extern protected task run_sba_round(jtag_rv_debugger debugger, sba_access_size_e size,
                                      bit [31:0] addr);

  // Run one system bus access of size bytes at addr, a read or a write of wdata
  extern protected task run_sba(jtag_rv_debugger debugger, bit is_read, sba_access_size_e size,
                                bit [31:0] addr, bit [31:0] wdata);

  // Return the bytes of the system bus memory at addr, as the subordinate agent answers them
  extern protected function bit [31:0] sys_mem_word(bit [31:0] addr, int unsigned bytes);
endclass : riscv_debug_module_main_vseq


function riscv_debug_module_main_vseq::new(string name = "");
  super.new(name);
endfunction : new

task riscv_debug_module_main_vseq::body();
  jtag_rv_debugger debugger;
  axi_sub_rsp_seq  rsp_seq;
  uvm_event        released_read = new("released_read");

  `DV_CHECK_FATAL(m_seq_cfg != null, "The test has not handed over m_seq_cfg")
  debugger = create_debugger();

  // The system bus answers for the whole session
  rsp_seq = axi_sub_rsp_seq::type_id::create("rsp_seq");
  `DV_CHECK_RANDOMIZE_FATAL(rsp_seq)
  rsp_seq.m_latency_max = m_seq_cfg.sys_latency_max;
  fork
    rsp_seq.start(m_sys_sqr, this);
  join_none

  fork
    debugger_thread(debugger, released_read);
    hart_thread();
    system_thread(released_read);
  join

  rsp_seq.stop();
endtask : body

function jtag_rv_debugger riscv_debug_module_main_vseq::create_debugger();
  jtag_rv_debugger debugger = jtag_rv_debugger::type_id::create("debugger");

  debugger.set_cfg(cfg.m_jtag_agent_cfg);
  debugger.set_ral(cfg.jtag_dmi_ral);
  // The predictor is the only one to write the register model from what the monitors see
  debugger.predict_dmi_writes = 1'b0;
  return debugger;
endfunction : create_debugger

task riscv_debug_module_main_vseq::debugger_thread(jtag_rv_debugger debugger,
                                                   uvm_event released_read);
  riscv_debug_module_dtm_read_seq      dtm_read;
  riscv_debug_module_dm_activate_seq   activate;
  riscv_debug_module_ack_havereset_seq ack_havereset;
  riscv_debug_module_halt_seq          halt;
  riscv_debug_module_resume_seq        resume;
  riscv_debug_module_ndmreset_seq      ndmreset;

  dtm_read = riscv_debug_module_dtm_read_seq::type_id::create("dtm_read");
  `DV_CHECK_RANDOMIZE_FATAL(dtm_read)
  run_step(dtm_read, debugger);
  activate = riscv_debug_module_dm_activate_seq::type_id::create("activate");
  `DV_CHECK_RANDOMIZE_FATAL(activate)
  run_step(activate, debugger);
  ack_havereset = riscv_debug_module_ack_havereset_seq::type_id::create("ack_havereset");
  `DV_CHECK_RANDOMIZE_FATAL(ack_havereset)
  run_step(ack_havereset, debugger);

  repeat (m_seq_cfg.num_halt_rounds) begin
    halt = riscv_debug_module_halt_seq::type_id::create("halt");
    `DV_CHECK_RANDOMIZE_FATAL(halt)
    run_step(halt, debugger);
    resume = riscv_debug_module_resume_seq::type_id::create("resume");
    `DV_CHECK_RANDOMIZE_FATAL(resume)
    run_step(resume, debugger);
  end

  begin
    bit lane_shift_seen = 1'b0;

    for (int unsigned round = 0; round < m_seq_cfg.num_sba_rounds; round++) begin
      // The last round sits above the first lane of its bus word when no round before it did, so
      // that the lanes of the address carry one access, with the number of rounds unchanged
      bit               shift = (round + 1 == m_seq_cfg.num_sba_rounds) && !lane_shift_seen;
      sba_access_size_e size;
      bit [31:0]        addr;

      `DV_CHECK_STD_RANDOMIZE_WITH_FATAL(size,
          size <= m_seq_cfg.sba_max_size;
          shift -> size < SbaAccessSize64b;)
      `DV_CHECK_STD_RANDOMIZE_WITH_FATAL(addr,
          addr inside {[m_seq_cfg.sba_addr_lo:m_seq_cfg.sba_addr_hi]};
          (addr & ((1 << size) - 1)) == 0;
          shift -> (addr % cfg.m_bus_bytes) != 0;)
      lane_shift_seen |= (addr % cfg.m_bus_bytes) != 0;
      run_sba_round(debugger, size, addr);
    end
  end

  repeat (m_seq_cfg.num_ndmresets) begin
    ndmreset = riscv_debug_module_ndmreset_seq::type_id::create("ndmreset");
    ndmreset.m_released_read = released_read;
    `DV_CHECK_RANDOMIZE_WITH_FATAL(ndmreset, m_hold <= m_seq_cfg.ndmreset_hold_max;)
    run_step(ndmreset, debugger);
    ack_havereset = riscv_debug_module_ack_havereset_seq::type_id::create("ack_havereset");
    `DV_CHECK_RANDOMIZE_FATAL(ack_havereset)
    run_step(ack_havereset, debugger);
  end
endtask : debugger_thread

task riscv_debug_module_main_vseq::hart_thread();
  riscv_debug_module_hart_halt_seq   halt;
  riscv_debug_module_hart_resume_seq resume;

  repeat (m_seq_cfg.num_halt_rounds) begin
    halt            = riscv_debug_module_hart_halt_seq::type_id::create("halt");
    halt.cfg        = cfg;
    halt.m_hart_sqr = m_hart_sqr;
    `DV_CHECK_RANDOMIZE_WITH_FATAL(halt, m_delay <= m_seq_cfg.hart_delay_max;)
    halt.start(null, this);
    resume            = riscv_debug_module_hart_resume_seq::type_id::create("resume");
    resume.cfg        = cfg;
    resume.m_hart_sqr = m_hart_sqr;
    `DV_CHECK_RANDOMIZE_WITH_FATAL(resume, m_delay <= m_seq_cfg.hart_delay_max;)
    resume.start(null, this);
  end
endtask : hart_thread

task riscv_debug_module_main_vseq::system_thread(uvm_event released_read);
  riscv_debug_module_ndmreset_ack_seq ack;

  repeat (m_seq_cfg.num_ndmresets) begin
    ack                 = riscv_debug_module_ndmreset_ack_seq::type_id::create("ack");
    ack.cfg             = cfg;
    ack.m_released_read = released_read;
    `DV_CHECK_RANDOMIZE_WITH_FATAL(ack, m_delay <= m_seq_cfg.ack_delay_max;)
    ack.start(null, this);
  end
endtask : system_thread

task riscv_debug_module_main_vseq::run_step(riscv_debug_module_debugger_base_seq step,
                                            jtag_rv_debugger debugger);
  step.cfg      = cfg;
  step.debugger = debugger;
  step.start(null, this);
endtask : run_step

task riscv_debug_module_main_vseq::run_sba_round(jtag_rv_debugger debugger,
                                                 sba_access_size_e size, bit [31:0] addr);
  int unsigned bytes = 1 << int'(size);
  bit [31:0]   mask  = (bytes == 4) ? 'hffff_ffff : ((32'd1 << (8 * bytes)) - 1);
  bit [31:0]   other;
  bit [31:0]   wdata;
  int unsigned tries = 0;

  `DV_CHECK_STD_RANDOMIZE_FATAL(wdata)
  // Bytes the system bus holds on its own, which differ from the word written so that a read that
  // echoes the write shows. The address moves until they do, never the data of the write.
  do begin
    `DV_CHECK_STD_RANDOMIZE_WITH_FATAL(other,
        other inside {[m_seq_cfg.sba_addr_lo:m_seq_cfg.sba_addr_hi]};
        (other & ((1 << size) - 1)) == 0;
        other != addr;)
    tries++;
    if (tries > 16) begin
      `uvm_fatal(`gfn, "No address found whose bytes differ from the data written")
    end
  end while ((sys_mem_word(other, bytes) & mask) == (wdata & mask));
  run_sba(debugger, 1'b0, size, addr, wdata);
  run_sba(debugger, 1'b1, size, addr, wdata);
  run_sba(debugger, 1'b1, size, other, wdata);
endtask : run_sba_round

task riscv_debug_module_main_vseq::run_sba(jtag_rv_debugger debugger, bit is_read,
                                           sba_access_size_e size, bit [31:0] addr,
                                           bit [31:0] wdata);
  riscv_debug_module_sba_seq sba = riscv_debug_module_sba_seq::type_id::create("sba");

  sba.cfg      = cfg;
  sba.debugger = debugger;
  `DV_CHECK_RANDOMIZE_WITH_FATAL(sba,
      m_is_read == local::is_read;
      m_size == local::size;
      m_addr == local::addr;
      m_wdata == local::wdata;)
  sba.start(null, this);
endtask : run_sba

function bit [31:0] riscv_debug_module_main_vseq::sys_mem_word(bit [31:0] addr,
                                                               int unsigned bytes);
  bit [31:0] word = '0;

  for (int unsigned i = 0; i < bytes; i++) begin
    word[8 * i +: 8] = cfg.m_sys_cfg.m_mem.read_byte(64'(addr) + i);
  end
  return word;
endfunction : sys_mem_word
