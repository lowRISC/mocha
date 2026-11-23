// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// What tagctrl_predictor accepts as the outcome of one access, and how an observed access is
// compared against it. The specification often allows more than one outcome, so an expectation
// holds a set of acceptable values or leaves parts unchecked, rather than a single value.
virtual class tagctrl_exp extends uvm_object;

  // What the last compare checked: read bytes, chunks whose tag was required clear, and chunks
  // whose tag was required set
  int unsigned n_bytes_checked;
  int unsigned n_clear_tags_checked;
  int unsigned n_set_tags_checked;

  // Standard SV/UVM methods
  extern function new(string name = "");

  // Class specific methods
  // Compare an observed access, adding a description of each mismatch to errors
  pure virtual function void compare(axi_mon_item item, ref string errors[$]);
endclass : tagctrl_exp


function tagctrl_exp::new(string name = "");
  super.new(name);
endfunction : new
