// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The widest constrained-random self-test, which every other test narrows. It draws the knobs of
// the run once and hands them to axi_agent_main_vseq. A derived test replaces axi_agent_seq_cfg
// with a derived class to narrow the knobs, and fixes bus widths in initialize_env_cfg().

class axi_agent_main_test extends dv_base_test #(
    .CFG_T(axi_agent_env_cfg),
    .ENV_T(axi_agent_env)
  );
  `uvm_component_utils(axi_agent_main_test)

  // Knobs of the run
  axi_agent_seq_cfg m_seq_cfg;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);

  // Methods extending base methods from dv_base_test
  extern function void configure_sequence(uvm_sequence seq);
endclass : axi_agent_main_test


function axi_agent_main_test::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void axi_agent_main_test::build_phase(uvm_phase phase);
  super.build_phase(phase);
  m_seq_cfg = axi_agent_seq_cfg::type_id::create("m_seq_cfg");
  `DV_CHECK_RANDOMIZE_FATAL(m_seq_cfg)
  `uvm_info(get_full_name(), $sformatf("Knobs (%0s): %0s", m_seq_cfg.get_type_name(),
                                       m_seq_cfg.convert2string()), UVM_LOW)
endfunction : build_phase

function void axi_agent_main_test::configure_sequence(uvm_sequence seq);
  axi_agent_main_vseq main_vseq;

  super.configure_sequence(seq);
  if ($cast(main_vseq, seq)) begin
    main_vseq.m_seq_cfg = m_seq_cfg;
  end
endfunction : configure_sequence
