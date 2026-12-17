// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class uart16550_csr_banking_vseq extends uart16550_base_vseq;
  `uvm_object_utils(uart16550_csr_banking_vseq)
  `uvm_object_new

  virtual task body();
    uvm_status_e status;
    uart_item first;
    bit [31:0] alias_addr = ($urandom() & 32'hffff_ffc0) | 32'h40 | SCR;
    reset_dut();
    csr_wr(LCR, 32'h83);
    cfg.dl_ral.dll.write(status, 32'ha5);
    `DV_CHECK_EQ(status, UVM_IS_OK)
    cfg.dl_ral.dlm.write(status, 32'h5a);
    `DV_CHECK_EQ(status, UVM_IS_OK)
    csr_rd(DLL);
    csr_rd(DLM);

    csr_wr(LCR, 32'h03);
    csr_rd(IER); // Observe any leak from the DLM write before overwriting IER.
    csr_wr(IER, 32'h0d);  // ETBEI remains clear; no receive data or line error is present.
    csr_rd(IER);
    csr_rd(RBR_THR);
    csr_wr(SCR, 32'h3c);
    csr_rd(SCR + 32'h20);
    csr_wr(SCR + 32'h20, 32'hb7);
    csr_rd(SCR);
    csr_wr(alias_addr, 32'h68);
    csr_rd(SCR);
    csr_rd(32'h4100_0000 + SCR);

    // Non-low byte writes cannot change a register; masked reads have no register effect.
    csr_wr(SCR, 32'hffffffa5, 4'he);
    csr_rd(SCR);
    csr_rd(SCR, 4'he);
    csr_wr(SCR, 32'hffffff96);
    csr_rd(SCR);

    csr_wr(LCR, 32'h83);
    csr_rd(DLL);
    csr_rd(DLM);
    csr_wr(LCR, 32'h03);
    csr_rd(IER);
    csr_wr(IER, 0);

    // FCR is write-only at the IIR read address. Check its observable enable indication.
    cfg.wo_ral.fcr.write(status, 32'h07);
    `DV_CHECK_EQ(status, UVM_IS_OK)
    csr_rd(IIR_FCR);
    cfg.wo_ral.fcr.write(status, 0);
    `DV_CHECK_EQ(status, UVM_IS_OK)
    csr_rd(IIR_FCR);

    // A masked read must not pop the receive FIFO.
    send_rx(8'hb6);
    poll_lsr(8'h01);
    csr_rd(RBR_THR, 4'he);
    csr_rd(LSR);
    csr_rd(RBR_THR);
    csr_rd(LSR);

    // THR writes must transmit rather than corrupt DLL; reads at that address still select RBR.
    cfg.wo_ral.thr.write(status, 32'h96);
    `DV_CHECK_EQ(status, UVM_IS_OK)
    // The first frame is shifting at 1 Mbaud. Flush only the queued byte.
    #2us;
    csr_wr(RBR_THR, 8'h39);
    csr_wr(IIR_FCR, 8'h05);
    wait_tx(1);
    #(QuietWindowNs * 1ns);

    // During the stop bit the next byte can already be in the shifter.
    // Clear the FIFO before the monitor publishes 0x96. Only 0x5a is discarded.
    csr_wr(RBR_THR, 8'h96);
    csr_wr(RBR_THR, 8'h39);
    csr_wr(RBR_THR, 8'h5a);
    wait (cfg.m_uart_agent_cfg.vif.uart_tx_clk_pulses == 1);
    csr_wr(IIR_FCR, 8'h05);
    wait_tx(2);
    #(QuietWindowNs * 1ns);

    // Clear just after publication and poll through the next stop bit.
    // The monitor still owes us 0x39 even if TEMT rises before its sample.
    csr_wr(RBR_THR, 8'h96);
    csr_wr(RBR_THR, 8'h39);
    p_sequencer.tx_fifo.get(first);
    csr_wr(IIR_FCR, 8'h05);
    poll_lsr(8'h60);
    wait_tx(1);
    #(QuietWindowNs * 1ns);

    csr_rd(RBR_THR);
    csr_wr(LCR, 32'h83);
    csr_rd(DLL);
    csr_rd(DLM);
    csr_wr(LCR, 32'h03);
  endtask

endclass
