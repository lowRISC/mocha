// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Virtual sequence for the chip-level test of a SW failure
//
// SW reports a failure through the SW-DV window. sw_test_status_if reports it as an error, which
// fails any other test. Here the vseq expects that failure: it demotes the error and checks that SW
// failed and that the error came exactly once. The test therefore passes only if the testbench
// catches a failing SW test.
class top_chip_dv_test_framework_fail_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_test_framework_fail_vseq)

  // Demotes and counts the error that sw_test_status_if reports when SW fails
  local top_chip_dv_sw_fail_catcher m_catcher;

  // Standard SV/UVM methods
  extern function new(string name = "");
  // Install the catcher before SW can run
  extern task pre_start();
  // Check the verdict once SW has reported it, then remove the catcher
  extern task post_start();
endclass : top_chip_dv_test_framework_fail_vseq


function top_chip_dv_test_framework_fail_vseq::new(string name = "");
  super.new(name);
endfunction : new

task top_chip_dv_test_framework_fail_vseq::pre_start();
  m_catcher = top_chip_dv_sw_fail_catcher::type_id::create("m_catcher");
  uvm_report_cb::add(null, m_catcher);
  super.pre_start();
endtask : pre_start

task top_chip_dv_test_framework_fail_vseq::post_start();
  super.post_start();

  `DV_CHECK_EQ(cfg.sw_test_status_vif.sw_test_status, SwTestStatusFailed, "SW verdict")
  `DV_CHECK_EQ(m_catcher.num_caught, 1, "SW failures reported by sw_test_status_if")
  uvm_report_cb::delete(null, m_catcher);
endtask : post_start
