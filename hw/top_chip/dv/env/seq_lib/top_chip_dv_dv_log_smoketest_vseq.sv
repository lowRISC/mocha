// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class top_chip_dv_dv_log_smoketest_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_dv_log_smoketest_vseq)

  string exp_messages[] = '{
    "SW-DV log smoketest starting...",
    "a = 10, b = 20, c = 12",
    "a + b + c = 42",
    "Smoke test for the SW-DV log interface, completed successfully!"
  };

  extern function new(string name = "");
  extern task body();
endclass : top_chip_dv_dv_log_smoketest_vseq


function top_chip_dv_dv_log_smoketest_vseq::new(string name = "");
  super.new(name);
endfunction : new

task top_chip_dv_dv_log_smoketest_vseq::body();
  if (cfg == null) begin
    set_handles();
  end

  // Check each expected message inline as the event fires. This ensures we sample printed_log
  // in the same delta as the event.
  for (int i = 0; i < exp_messages.size(); i++) begin
    string actual;
    @(cfg.sw_logger_vif.printed_log_event);
    actual = printed_sw_log();
    if (actual != exp_messages[i]) begin
      `uvm_error(get_full_name(),
                 $sformatf("Log message mismatch at index %0d. Expected '%0s' but saw '%0s'.",
                           i, exp_messages[i], actual))
    end
  end
endtask : body
