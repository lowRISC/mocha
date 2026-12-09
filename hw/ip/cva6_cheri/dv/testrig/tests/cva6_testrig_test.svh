// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The DII driver keeps the test running until TestRIG has finished and closed its connection.
class cva6_testrig_test extends uvm_test;
  `uvm_component_utils(cva6_testrig_test)
  `uvm_component_new

  cva6_testrig_env testrig_env;

  virtual function void build_phase(uvm_phase phase);
    dv_report_server m_dv_report_server = new();

    super.build_phase(phase);
    // Prints the TEST PASSED/FAILED CHECKS line that dvsim looks for.
    uvm_report_server::set_server(m_dv_report_server);

    testrig_env = cva6_testrig_env::type_id::create("testrig_env", this);
  endfunction
endclass
