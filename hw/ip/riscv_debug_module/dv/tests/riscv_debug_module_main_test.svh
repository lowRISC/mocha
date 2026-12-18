// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// riscv_debug_module_main_vseq with the knobs of riscv_debug_module_seq_cfg. The tests derived
// from it narrow the knobs.
class riscv_debug_module_main_test extends riscv_debug_module_base_test;
  `uvm_component_utils(riscv_debug_module_main_test)

  // Knobs of the run, created through the factory and randomized in build_phase. A derived test
  // narrows them by overriding riscv_debug_module_seq_cfg with a derived class.
  riscv_debug_module_seq_cfg m_seq_cfg;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);

  // Class specific methods

  // Set the checks the scoreboard must make, from the knobs
  extern protected function void set_min_checks();
endclass : riscv_debug_module_main_test


function riscv_debug_module_main_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void riscv_debug_module_main_test::build_phase(uvm_phase phase);
  super.build_phase(phase);
  m_seq_cfg = riscv_debug_module_seq_cfg::type_id::create("m_seq_cfg");
  `DV_CHECK_RANDOMIZE_FATAL(m_seq_cfg)
endfunction : build_phase

task riscv_debug_module_main_test::run_phase(uvm_phase phase);
  riscv_debug_module_main_vseq vseq = riscv_debug_module_main_vseq::type_id::create("vseq");

  init_vseq(vseq);
  vseq.m_seq_cfg = m_seq_cfg;
  `uvm_info(`gfn, $sformatf("Knobs (%0s): %0s", m_seq_cfg.get_type_name(),
                            m_seq_cfg.convert2string()), UVM_LOW)
  set_min_checks();
  `DV_CHECK_RANDOMIZE_FATAL(vseq)
  phase.raise_objection(this);
  vseq.start(null);
  // Let the monitors and the protocol assertions see a response that the DUT would repeat or a
  // transaction it would start after the last one
  cfg.clk_rst_vif.wait_clks(10);
  phase.drop_objection(this);
endtask : run_phase

function void riscv_debug_module_main_test::set_min_checks();
  // IDCODE and dtmcs; dmcontrol, hartinfo and abstractcs at least once; dmstatus at each halt and
  // each resume, once halted with the request cleared, with the hart reset at the activation and
  // after each ndmreset and again before each acknowledgement, right after each acknowledgement,
  // and once while each ndmreset waits for its acknowledgement; sbcs with its presets at the
  // activation and at the first poll, idle before each system bus access but the first, and done
  // after each of them; dmactive and ackhavereset at least
  cfg.m_min_checks[ChkDtmIdcode]             = 1;
  cfg.m_min_checks[ChkDtmDtmcs]              = 1;
  cfg.m_min_checks[ChkDmiDmcontrolRead]      = 1;
  cfg.m_min_checks[ChkDmiDmstatusRead]       = 2 * m_seq_cfg.num_halt_rounds;
  cfg.m_min_checks[ChkDmiDmstatusHaltedRead] = m_seq_cfg.num_halt_rounds;
  cfg.m_min_checks[ChkDmiDmstatusPendingRead] = m_seq_cfg.num_ndmresets;
  cfg.m_min_checks[ChkDmiDmstatusHaveresetRead] = 1 + m_seq_cfg.num_ndmresets;
  cfg.m_min_checks[ChkDmiDmstatusStickyRead] = 1 + m_seq_cfg.num_ndmresets;
  cfg.m_min_checks[ChkDmiDmstatusAckedRead]  = 1 + m_seq_cfg.num_ndmresets;
  cfg.m_min_checks[ChkDmiHartinfoRead]       = 1;
  cfg.m_min_checks[ChkDmiAbstractcsRead]     = 1;
  cfg.m_min_checks[ChkDmiSbcsResetRead]      = (m_seq_cfg.num_sba_rounds > 0) ? 2 : 1;
  cfg.m_min_checks[ChkDmiSbcsIdleRead]       = (m_seq_cfg.num_sba_rounds > 0) ?
                                               3 * m_seq_cfg.num_sba_rounds - 1 : 0;
  cfg.m_min_checks[ChkDmiSbcsDoneRead]       = 3 * m_seq_cfg.num_sba_rounds;
  cfg.m_min_checks[ChkDmiWrite]              = 2;
  // The halt and resume entries of the ROM, a go and a resume poll, HALTED and RESUMING of each
  // round, and the request that starts it
  cfg.m_min_checks[ChkRomHaltRead]           = m_seq_cfg.num_halt_rounds;
  cfg.m_min_checks[ChkRomResumeRead]         = m_seq_cfg.num_halt_rounds;
  cfg.m_min_checks[ChkFlagsRead]             = 2 * m_seq_cfg.num_halt_rounds;
  cfg.m_min_checks[ChkHaltedWrite]           = m_seq_cfg.num_halt_rounds;
  cfg.m_min_checks[ChkResumingWrite]         = m_seq_cfg.num_halt_rounds;
  cfg.m_min_checks[ChkDebugReqRise]          = m_seq_cfg.num_halt_rounds;
  // The write and the two reads of each system bus round, and each reset request
  cfg.m_min_checks[ChkSbaWrite]              = m_seq_cfg.num_sba_rounds;
  cfg.m_min_checks[ChkSbaRead]               = 2 * m_seq_cfg.num_sba_rounds;
  cfg.m_min_checks[ChkNdmresetReqRise]       = m_seq_cfg.num_ndmresets;
endfunction : set_min_checks
