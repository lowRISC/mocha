// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class uart16550_virtual_sequencer extends uvm_sequencer;
  `uvm_component_utils(uart16550_virtual_sequencer)
  `uvm_component_new

  uart16550_env_cfg cfg;
  uart16550_tl_access bus;
  uart_sequencer uart_sqr;
  uvm_tlm_analysis_fifo #(uart_item) tx_fifo;

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    bus = uart16550_tl_access::type_id::create("bus");
    tx_fifo = new("tx_fifo", this);
  endfunction

  function void setup_model(dv_base_reg_block model);
    uvm_reg regs[$];
    model.get_registers(regs);
    // Reggen's default u_reg hierarchy does not describe this wrapper. Use frontdoor only.
    model.clear_hdl_path("ALL");
    foreach (regs[i]) begin
      uart16550_reg_frontdoor fd = uart16550_reg_frontdoor::type_id::create(
          {model.get_name(), "_", regs[i].get_name(), "_fd"});
      regs[i].clear_hdl_path("ALL");
      fd.bus = bus;
      fd.addr = regs[i].get_offset();
      fd.sequencer = bus.tl_sequencer_h;
      regs[i].set_frontdoor(fd);
    end
    model.default_map.set_sequencer(bus.tl_sequencer_h, null);
    model.reset();
  endfunction

endclass
