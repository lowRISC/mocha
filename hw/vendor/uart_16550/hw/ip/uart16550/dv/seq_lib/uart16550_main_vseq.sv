// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class uart16550_seq_cfg extends uvm_object;
  `uvm_object_utils(uart16550_seq_cfg)
  `uvm_object_new

  rand bit [7:0] tx_bytes[4];
  rand bit [7:0] rx_bytes[4];
endclass

class uart16550_main_vseq extends uart16550_base_vseq;
  `uvm_object_utils(uart16550_main_vseq)
  `uvm_object_new

  task configure_uart();
    csr_rd(IER);
    csr_rd(IIR_FCR);
    csr_rd(LCR);
    csr_rd(MCR);
    csr_rd(LSR);
    csr_rd(MSR);

    csr_wr(LCR, 8'h83);
    csr_rd(LCR);
    csr_wr(DLL, 3);
    csr_wr(DLM, 0);
    csr_rd(DLL);
    csr_rd(DLM);
    csr_wr(LCR, 8'h03);
    csr_rd(LCR);
    csr_wr(IIR_FCR, 7);
    csr_rd(IIR_FCR);
    csr_wr(SCR, 8'ha5);
    csr_rd(SCR);
  endtask

  virtual task body();
    uart16550_seq_cfg knobs = uart16550_seq_cfg::type_id::create("knobs");
    `DV_CHECK_RANDOMIZE_FATAL(knobs)
    reset_dut();
    configure_uart();
    foreach (knobs.tx_bytes[i]) csr_wr(RBR_THR, knobs.tx_bytes[i]);
    csr_rd(LSR); // Sample THRE and TEMT before the first frame completes.
    wait_tx($size(knobs.tx_bytes));
    foreach (knobs.rx_bytes[i]) begin
      send_rx(knobs.rx_bytes[i]);
      poll_lsr(8'h01);
      csr_rd(RBR_THR);
    end
    #(QuietWindowNs * 1ns);
    csr_rd(LSR);
  endtask
endclass
