// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// axi_riscv_atomics_main_vseq with the knobs of axi_riscv_atomics_seq_cfg. The tests derived from
// it narrow the knobs.
class axi_riscv_atomics_main_test extends axi_riscv_atomics_base_test;
  `uvm_component_utils(axi_riscv_atomics_main_test)

  // Knobs of the run, created through the factory and randomized in build_phase. A derived test
  // narrows them by overriding axi_riscv_atomics_seq_cfg with a derived class.
  axi_riscv_atomics_seq_cfg m_seq_cfg;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);
endclass : axi_riscv_atomics_main_test


function axi_riscv_atomics_main_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_riscv_atomics_main_test::build_phase(uvm_phase phase);
  super.build_phase(phase);
  m_seq_cfg = axi_riscv_atomics_seq_cfg::type_id::create("m_seq_cfg");
  `DV_CHECK_RANDOMIZE_FATAL(m_seq_cfg)
endfunction : build_phase

task axi_riscv_atomics_main_test::run_phase(uvm_phase phase);
  axi_riscv_atomics_main_vseq vseq = axi_riscv_atomics_main_vseq::type_id::create("vseq");
  axi_riscv_atomics_access_e  kind;

  init_vseq(vseq);
  vseq.m_seq_cfg = m_seq_cfg;
  `uvm_info(`gfn, $sformatf("Knobs (%0s): %0s", m_seq_cfg.get_type_name(),
                            m_seq_cfg.convert2string()), UVM_LOW)
  vseq.plan();
  cfg.m_num_accesses = m_seq_cfg.num_accesses;
  // The scoreboard checks that each kind of access reaches the bus as often as planned
  kind = kind.first();
  do begin
    cfg.m_num_of_kind[kind] = vseq.num_of_kind(kind);
    kind = kind.next();
  end while (kind != kind.first());
  `DV_CHECK_RANDOMIZE_FATAL(vseq)
  phase.raise_objection(this);
  vseq.start(null);
  // Let the monitors and the protocol assertions see a response that the DUT would repeat or a
  // transaction it would start after the last access
  cfg.clk_rst_vif.wait_clks(10);
  phase.drop_objection(this);
endtask : run_phase
