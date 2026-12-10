// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class top_chip_dv_top_port_interface_smoke_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_top_port_interface_smoke_vseq)

  // Random key to be driven to the top key port by SW
  protected rand bit [top_port_interface_pkg::KeyWidth-1:0] key_value;

  // Rollback counter to be driven to the top port by VIF
  protected rand bit [top_port_interface_pkg::RollbackCounterWidth-1:0] rollback_counter_value;

  // Standard SV/UVM methods
  extern function new(string name="");
  extern task body();

  // Methods extending base methods from top_chip_dv_base_vseq
  extern virtual task dut_init(string reset_kind = "HARD");

  // Class specific methods
  //
  // Wait for the pattern to appear on the key interface output pins
  extern virtual task wait_for_pattern(logic [top_port_interface_pkg::KeyWidth-1:0] exp_val);
endclass : top_chip_dv_top_port_interface_smoke_vseq

function top_chip_dv_top_port_interface_smoke_vseq::new (string name = "");
  super.new(name);
endfunction : new

task top_chip_dv_top_port_interface_smoke_vseq::body();
  super.body();

  // Wait for reset to deassert
  cfg.sys_clk_vif.wait_for_reset(.wait_negedge(1'b0), .wait_posedge(1'b1));

  // Check that key output is 0 after reset
  `DV_CHECK_EQ(cfg.key_vif.sample(), '0, "Key output not 0 after reset")

  // Key output should then be driven to a 0x55 bit pattern
  wait_for_pattern({(top_port_interface_pkg::KeyWidth / 8){8'h55}});

  // Key output should then be driven to a 0xAA bit pattern
  wait_for_pattern({(top_port_interface_pkg::KeyWidth / 8){8'hAA}});

  // Key output should then be driven to the random key for this seed
  wait_for_pattern(key_value);
endtask : body

task top_chip_dv_top_port_interface_smoke_vseq::dut_init(string reset_kind = "HARD");
  bit [7:0] key_bytes[] = new[top_port_interface_pkg::KeyWidth / 8];
  bit [7:0] rollback_counter_bytes[] = new[
    ((top_port_interface_pkg::RollbackCounterWidth + 64 - 1) / 64) * 8
  ];

  super.dut_init(reset_kind);

  // Bits zeroed by default
  foreach (key_bytes[i]) begin
    key_bytes[i] = '0;
  end
  foreach (rollback_counter_bytes[i]) begin
    rollback_counter_bytes[i] = '0;
  end

  // Copy values of key and rollback counter
  for (int i = 0; i < ($bits(key_value) / 8); ++i) begin
    key_bytes[i] = key_value[i * 8 +: 8];
  end
  for (int i = 0; i < ($bits(rollback_counter_value) / 8); ++i) begin
    rollback_counter_bytes[i] = rollback_counter_value[i * 8 +: 8];
  end

  // Overwrite expected key and rollback counter value in SW
  sw_symbol_backdoor_overwrite("key_value", key_bytes);
  sw_symbol_backdoor_overwrite("rollback_counter_value", rollback_counter_bytes);

  // Drive rollback counter value with VIF
  cfg.rollback_counter_vif.drive(rollback_counter_value);

  // Display the random values to help dubugging
  `uvm_info(`gfn, $sformatf("Key value: 0x%x", key_value), UVM_LOW)
  `uvm_info(`gfn, $sformatf("Rollback counter value: 0x%x", rollback_counter_value), UVM_LOW)
endtask : dut_init

task top_chip_dv_top_port_interface_smoke_vseq::wait_for_pattern(
  logic [top_port_interface_pkg::KeyWidth-1:0] exp_val
);
  `DV_SPINWAIT(wait(cfg.key_vif.pins === exp_val);,
               $sformatf("Timed out waiting for key output == %0h", exp_val))
endtask : wait_for_pattern
