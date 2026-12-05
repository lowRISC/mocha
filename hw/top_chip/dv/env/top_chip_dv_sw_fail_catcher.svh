// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Report catcher that demotes to info the error sw_test_status_if reports when SW fails, and counts
// it
//
// A test in which SW must fail installs it, so that it can check the failure was reported without
// that report failing the test.
class top_chip_dv_sw_fail_catcher extends uvm_report_catcher;
  `uvm_object_utils(top_chip_dv_sw_fail_catcher)

  // Message of the error sw_test_status_if reports when SW fails
  localparam string SwFailMsg = "==== SW TEST FAILED ====";

  // End of the ID of that error, the instance path of sw_test_status_if, as tb.sv binds it
  localparam string SwStatusIdEnd = ".u_sw_test_status_if";

  // Number of errors demoted so far
  int unsigned num_caught;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function action_e catch();
endclass : top_chip_dv_sw_fail_catcher


function top_chip_dv_sw_fail_catcher::new(string name = "");
  super.new(name);
endfunction : new

function uvm_report_catcher::action_e top_chip_dv_sw_fail_catcher::catch();
  string id      = get_id();
  string id_end  = SwStatusIdEnd;
  bit    from_if = id.len() >= id_end.len() &&
                   id.substr(id.len() - id_end.len(), id.len() - 1) == id_end;

  if (get_severity() == UVM_ERROR && get_message() == SwFailMsg && from_if) begin
    set_severity(UVM_INFO);
    num_caught++;
  end
  return THROW;
endfunction : catch
