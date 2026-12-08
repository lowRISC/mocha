// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class top_chip_dv_key_interface_smoke_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_key_interface_smoke_vseq)

  // Standard SV/UVM methods
  extern function new(string name="");
  extern task body();

  // Class specific methods
  //
  // Wait for the pattern to appear on the key interface output pins
  extern virtual task wait_for_pattern(logic [key_interface_pkg::KeyWidth-1:0] exp_val);
endclass : top_chip_dv_key_interface_smoke_vseq

function top_chip_dv_key_interface_smoke_vseq::new (string name = "");
  super.new(name);
endfunction : new

task top_chip_dv_key_interface_smoke_vseq::body();
  super.body();

  // Wait for reset to deassert
  cfg.sys_clk_vif.wait_for_reset(.wait_negedge(1'b0), .wait_posedge(1'b1));

  // Check that key output is 0 after reset
  `DV_CHECK_EQ(cfg.key_interface_vif.sample(), '0, "Key output not 0 after reset")

  // Key output should then be driven to a 0x55 bit pattern
  wait_for_pattern({(key_interface_pkg::KeyWidth / 8){8'h55}});

  // Key output should then be driven to a 0xAA bit pattern
  wait_for_pattern({(key_interface_pkg::KeyWidth / 8){8'hAA}});

  // Key output should then be driven to the random key specified in the software smoke test
  wait_for_pattern(256'h0C5E1F85A45CCC11_CE0DC8FE88218435_7C9AD3E4F1B10538_4F7EC043D070498B);
endtask : body

task top_chip_dv_key_interface_smoke_vseq::wait_for_pattern(logic [key_interface_pkg::KeyWidth-1:0] exp_val);
  `DV_SPINWAIT(wait(cfg.key_interface_vif.pins === exp_val);,
               $sformatf("Timed out waiting for key output == %0h", exp_val))
endtask : wait_for_pattern
