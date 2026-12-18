// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Sample the control and status pins of the wrapper at every clock edge outside reset, and publish
// each change and the sample of the first clock edge after reset
class riscv_debug_module_pins_monitor extends uvm_monitor;
  `uvm_component_utils(riscv_debug_module_pins_monitor)

  // Set by the environment before build_phase
  riscv_debug_module_env_cfg cfg;

  uvm_analysis_port #(riscv_debug_module_pins_item) analysis_port;

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);
endclass : riscv_debug_module_pins_monitor


function riscv_debug_module_pins_monitor::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction : new

function void riscv_debug_module_pins_monitor::build_phase(uvm_phase phase);
  analysis_port = new("analysis_port", this);
endfunction : build_phase

task riscv_debug_module_pins_monitor::run_phase(uvm_phase phase);
  bit                 in_reset = 1'b1;
  bit                 last_was_release;
  logic [NumPins-1:0] last;

  forever begin
    riscv_debug_module_pins_item item;

    @(posedge cfg.clk_rst_vif.clk);
    if (!cfg.clk_rst_vif.rst_n) begin
      in_reset = 1'b1;
      continue;
    end
    item         = riscv_debug_module_pins_item::type_id::create("item");
    item.m_pins  = cfg.pins_vif.sample();
    if (in_reset) begin
      item.m_reset_release = 1'b1;
    end else if (last_was_release) begin
      item.m_after_release = 1'b1;
    end else if (item.m_pins === last) begin
      continue;
    end
    last_was_release = in_reset;
    in_reset         = 1'b0;
    last             = item.m_pins;
    analysis_port.write(item);
  end
endtask : run_phase
