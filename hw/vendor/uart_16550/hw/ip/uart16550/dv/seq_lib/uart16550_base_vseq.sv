// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class uart16550_base_vseq extends uvm_sequence;
  `uvm_object_utils(uart16550_base_vseq)
  `uvm_object_new
  `uvm_declare_p_sequencer(uart16550_virtual_sequencer)

  uart16550_env_cfg cfg;
  uart16550_tl_access bus;
  localparam int unsigned QuietWindowNs = 20_000;

  virtual task pre_start();
    cfg = p_sequencer.cfg;
    bus = p_sequencer.bus;
    cfg.clk_rst_vif.set_freq_mhz(50);
  endtask

  task reset_dut();
    if (cfg.m_uart_agent_cfg.is_active) cfg.m_uart_agent_cfg.vif.reset_uart_rx();
    csr_utils_pkg::reset_asserted();
    cfg.clk_rst_vif.apply_reset(.reset_width_clks(20));
    cfg.main_ral.reset();
    cfg.dl_ral.reset();
    cfg.wo_ral.reset();
    csr_utils_pkg::reset_deasserted();
    cfg.clk_rst_vif.wait_clks(1);
    repeat (AlertInitTimeoutClks) begin
      if (cfg.m_alert_agent_cfg.alert_init_done) return;
      cfg.clk_rst_vif.wait_clks(1);
    end
    `uvm_fatal(`gfn, "Alert monitor did not see initialization after reset")
  endtask

  task csr_wr(bit [31:0] addr, bit [31:0] data, bit [3:0] mask = 4'hf);
    bit [31:0] unused;
    bit error;
    bus.tl_access(1, addr, data, unused, error, mask);
  endtask

  task csr_rd(bit [31:0] addr, bit [3:0] mask = 4'hf);
    bit [31:0] unused;
    bit error;
    bus.tl_access(0, addr, 0, unused, error, mask);
  endtask

  // Use responses only for pacing. The scoreboard checks all reads, including early polls.
  task poll_lsr(bit [7:0] mask);
    bit [31:0] lsr;
    bit error;
    fork begin : poll
      fork
        begin
          do begin
            bus.tl_access(0, LSR, 0, lsr, error);
          end while ((lsr[7:0] & mask) != mask);
        end
        begin
          #20us;
          `uvm_fatal(`gfn, $sformatf("LSR bits 0x%02h not set within 20 us", mask))
        end
      join_any
      disable fork;
    end join
  endtask

  task send_rx(bit [7:0] value);
    uart_seq seq = uart_seq::type_id::create("seq");
    seq.set_sequencer(p_sequencer.uart_sqr);
    `DV_CHECK_RANDOMIZE_WITH_FATAL(seq, data == local::value; parity_err == 0; frame_err == 0;)
    seq.start(p_sequencer.uart_sqr);
  endtask

  task wait_tx(int unsigned count);
    uart_item item;
    fork begin : drain
      fork
        begin
          repeat (count) p_sequencer.tx_fifo.get(item);
        end
        begin
          #100us;
          `uvm_fatal(`gfn, $sformatf("Timed out waiting for %0d TX frames", count))
        end
      join_any
      disable fork;
    end join
    poll_lsr(8'h60);
  endtask
endclass
