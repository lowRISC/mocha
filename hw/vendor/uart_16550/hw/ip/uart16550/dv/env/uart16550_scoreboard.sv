// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`uvm_analysis_imp_decl(_tl)
`uvm_analysis_imp_decl(_tx)
`uvm_analysis_imp_decl(_rx)

class uart16550_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(uart16550_scoreboard)
  `uvm_component_new

  uart16550_env_cfg cfg;
  uvm_analysis_imp_tl #(uart16550_prediction_t, uart16550_scoreboard) tl_imp;
  uvm_analysis_imp_tx #(uart_item, uart16550_scoreboard) tx_imp;
  uvm_analysis_imp_rx #(uart_item, uart16550_scoreboard) rx_imp;

  local bit [7:0] tx_q[$], rx_q[$];
  local int unsigned tx_count, rx_count;
  local bit tx_busy, tx_busy_sampled;
  local logic [31:0] last_lsr;
  local bit expect_dr;
  local bit tx_published;
  local bit possible_tx_valid, pending_before_possible;
  local bit [7:0] possible_tx;

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    tl_imp = new("tl_imp", this);
    tx_imp = new("tx_imp", this);
    rx_imp = new("rx_imp", this);
  endfunction

  function void reset();
    tx_q.delete();
    rx_q.delete();
    tx_count = 0;
    rx_count = 0;
    tx_busy = 0;
    tx_busy_sampled = 0;
    tx_published = 0;
    possible_tx_valid = 0;
    pending_before_possible = 0;
    last_lsr = 'x;
    expect_dr = 0;
  endfunction

  // The monitor publishes at the stop-bit sample, then holds the final
  // pulse for another quarter bit. Track the actual callback across that gap.
  task run_phase(uvm_phase phase);
    forever begin
      wait (tx_published);
      wait (cfg.m_uart_agent_cfg.vif.uart_tx_clk_pulses == 0);
      tx_published = 0;
    end
  endtask

  function void write_tx(uart_item item);
    bit [7:0] expected;
    tx_count++;
    tx_published = 1;
    if (item.start_bit !== 0 || item.stop_bit !== 1)
      `uvm_error(`gfn, "Bad TX framing")
    // Between loading the shift register and observing the start bit, a FIFO
    // clear can leave one older byte ahead of subsequent THR writes.
    if (pending_before_possible) begin
      pending_before_possible = 0;
    end else if (possible_tx_valid) begin
      possible_tx_valid = 0;
      if (item.data === possible_tx) return;
    end
    if (!tx_q.size()) begin
      `uvm_error(`gfn, $sformatf("Unexpected TX frame 0x%02h", item.data))
      return;
    end
    expected = tx_q.pop_front();
    if (item.data !== expected)
      `uvm_error(`gfn, $sformatf("TX mismatch: got 0x%02h expected 0x%02h", item.data, expected))
  endfunction

  function void write_rx(uart_item item);
    if (item.start_bit !== 0 || item.stop_bit !== 1) begin
      `uvm_error(`gfn, "Bad RX framing")
      return;
    end
    rx_q.push_back(item.data);
  endfunction

  function void write_tl(uart16550_prediction_t p);
    case (p.action)
      ThrWrite: begin
        tx_q.push_back(p.expected);
        tx_busy = 1;
      end
      FifoClear: begin
        if (p.expected[1]) begin
          rx_q.delete();
          expect_dr = 0;
        end
        if (p.expected[2]) begin
          int pulses = cfg.m_uart_agent_cfg.vif.uart_tx_clk_pulses;
          // Keep the unpublished frame mandatory. At the stop bit a second
          // byte may already have left the FIFO before its start is visible.
          int keep = (pulses && !tx_published && tx_q.size()) ? 1 : 0;
          if (possible_tx_valid) begin
            // A repeated clear cannot promote another byte past the candidate.
            keep = pending_before_possible;
          end else if (pulses <= 1 && tx_q.size() > keep) begin
            possible_tx = tx_q[keep];
            possible_tx_valid = 1;
            pending_before_possible = keep;
          end
          while (tx_q.size() > keep) void'(tx_q.pop_back());
        end
      end
      MaskedRbrRead: begin
        if (p.actual !== 0) `uvm_error(`gfn, "Masked RBR read returned data")
        expect_dr = rx_q.size() != 0 && last_lsr[0] === 1'b1;
      end
      RbrRead: begin
        expect_dr = 0;
        if (rx_q.size()) begin
          p.expected = rx_q.pop_front();
          rx_count++;
        end else if (cfg.require_rx_before_read) begin
          `uvm_error(`gfn, "RBR read without an observed RX frame")
        end
        if (p.actual !== {24'b0, p.expected})
          `uvm_error(`gfn, $sformatf("RBR mismatch: got 0x%08h expected 0x%02h",
                                     p.actual, p.expected))
      end
      LsrRead: begin
        int pulses = cfg.m_uart_agent_cfg.vif.uart_tx_clk_pulses;
        int unsigned outstanding = tx_q.size();
        // TODO(lowRISC/uart-16550#22): TEMT rises at the start of the stop bit.
        // Discount only a frame still waiting for the monitor's stop-bit sample.
        if (pulses == 1 && !tx_published && outstanding &&
            (!possible_tx_valid || pending_before_possible)) outstanding--;
        last_lsr = p.actual;
        if ((p.actual & 32'hffff_ff9e) !== 0)
          `uvm_error(`gfn, $sformatf("LSR unexpected error or upper bits: 0x%08h", p.actual))
        if (expect_dr && p.actual[0] !== 1'b1)
          `uvm_error(`gfn, "LSR.DR cleared by a masked RBR read")
        if (p.actual[0] && !rx_q.size()) `uvm_error(`gfn, "Unexpected LSR.DR")
        if (outstanding && p.actual[6] !== 1'b0)
          `uvm_error(`gfn, "TEMT asserted with a TX frame outstanding")
        if (outstanding > 1) begin
          tx_busy_sampled = 1;
          if (p.actual[5] !== 1'b0)
            `uvm_error(`gfn, "THRE asserted with bytes still queued")
        end
        if (!tx_busy && p.actual[6:5] !== 2'b11) `uvm_error(`gfn, "Expected TX idle")
        if (p.actual[6:5] == 2'b11 && !tx_q.size() && pulses == 0) begin
          tx_busy = 0;
          possible_tx_valid = 0;
        end
      end
      RegRead: begin
        if (p.actual !== {24'b0, p.expected})
          `uvm_error(`gfn, $sformatf("CSR 0x%02h: got 0x%08h expected 0x%02h",
                                     p.addr, p.actual, p.expected))
      end
    endcase
  endfunction

  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if (tx_q.size() || rx_q.size())
      `uvm_error(`gfn, $sformatf("Unmatched bytes: TX %0d RX %0d", tx_q.size(), rx_q.size()))
    if (cfg.expected_tx >= 0) `DV_CHECK_EQ(tx_count, cfg.expected_tx)
    if (cfg.expected_rx >= 0) `DV_CHECK_EQ(rx_count, cfg.expected_rx)
    if (cfg.require_tx_busy_sample && !tx_busy_sampled)
      `uvm_error(`gfn, "No LSR sample with multiple TX bytes outstanding")
    if (cfg.check_final_lsr && last_lsr !== 32'h60)
      `uvm_error(`gfn, $sformatf("Final LSR 0x%08h, expected 0x60", last_lsr))
    `uvm_info(`gfn, $sformatf("Observed %0d TX frames and %0d RX reads", tx_count, rx_count),
              UVM_LOW)
  endfunction
endclass
