// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class uart16550_smoke_seq_cfg extends uart16550_seq_cfg;
  `uvm_object_utils(uart16550_smoke_seq_cfg)
  `uvm_object_new

  constraint directed_c {
    tx_bytes[0] == 8'h55;
    tx_bytes[1] == 8'h01;
    tx_bytes[2] == 8'h80;
    tx_bytes[3] == 8'h00;
    rx_bytes[0] == 8'haa;
    rx_bytes[1] == 8'h02;
    rx_bytes[2] == 8'h40;
    rx_bytes[3] == 8'h7e;
  }
endclass

class uart16550_smoke_test extends uart16550_base_test;
  `uvm_component_utils(uart16550_smoke_test)
  `uvm_component_new

  function void build_phase(uvm_phase phase);
    uart16550_seq_cfg::type_id::set_type_override(uart16550_smoke_seq_cfg::get_type());
    super.build_phase(phase);
    cfg.expected_tx = 4;
    cfg.expected_rx = 4;
    cfg.require_rx_before_read = 1;
    cfg.require_tx_busy_sample = 1;
    cfg.check_final_lsr = 1;
  endfunction

  virtual function uart16550_base_vseq make_vseq();
    return uart16550_main_vseq::type_id::create("main");
  endfunction
endclass
