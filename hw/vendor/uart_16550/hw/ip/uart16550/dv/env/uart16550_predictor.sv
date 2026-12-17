// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Model only the wrapper behavior used by the initial polled and CSR tests. Keep this
// reference state separate from the RAL mirrors updated by the common CSR sequences.
typedef enum bit [2:0] {
  RegRead, ThrWrite, RbrRead, LsrRead, FifoClear, MaskedRbrRead
} uart16550_action_e;
typedef struct packed {
  uart16550_action_e action;
  bit [31:0] addr;
  bit [7:0] expected;
  logic [31:0] actual;
} uart16550_prediction_t;

class uart16550_predictor extends uvm_subscriber #(tl_seq_item);
  `uvm_component_utils(uart16550_predictor)
  `uvm_component_new

  uvm_analysis_port #(uart16550_prediction_t) predictions;
  local bit [7:0] dll, dlm, ier, lcr, mcr, scr;
  local bit fifo_en;

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    predictions = new("predictions", this);
    reset();
  endfunction

  function void reset();
    dll = 0;
    dlm = 0;
    ier = 0;
    lcr = 8'h13;
    mcr = 0;
    scr = 0;
    fifo_en = 0;
  endfunction

  // The wrapper serializes requests. Apply only completed, successful low-lane writes.
  function void write(tl_seq_item t);
    uart16550_prediction_t p;
    bit [7:0] data = t.a_data[7:0];
    p.addr = t.a_addr & 32'h1f;
    p.actual = t.d_data;
    p.expected = 0;
    p.action = RegRead;
    if (t.d_error !== 1'b0) begin
      `uvm_error(`gfn, $sformatf("TL error at 0x%0h", t.a_addr))
      return;
    end
    if (t.a_opcode != tlul_pkg::Get) begin
      if (!t.a_mask[0]) return;
      case (p.addr)
        RBR_THR: if (lcr[7]) dll = data;
                 else begin
                   p.action = ThrWrite;
                   p.expected = data;
                   predictions.write(p);
                 end
        IER: if (lcr[7]) dlm = data;
             else ier = data & 8'h0f;
        IIR_FCR: begin
          fifo_en = data[0];
          p.action = FifoClear;
          p.expected = data;
          predictions.write(p);
        end
        LCR: lcr = (data & 8'hd8) | 8'h03;
        MCR: mcr = data & 8'h1f;
        SCR: scr = data;
        default: ; // LSR and MSR writes are ignored.
      endcase
      return;
    end

    // A masked read returns zero and must not consume an RBR entry.
    if (!t.a_mask[0] && p.addr == RBR_THR && !lcr[7]) p.action = MaskedRbrRead;
    if (t.a_mask[0]) begin
      case (p.addr)
        RBR_THR: if (lcr[7]) p.expected = dll;
                 else p.action = RbrRead;
        IER:     p.expected = lcr[7] ? dlm : ier;
        IIR_FCR: p.expected = fifo_en ? 8'hc1 : 8'h01;
        LCR:     p.expected = lcr;
        MCR:     p.expected = mcr;
        LSR:     p.action = LsrRead;
        MSR:     p.expected = 0; // Loopback is excluded from the V1 readback tests.
        SCR:     p.expected = scr;
        default: `uvm_error(`gfn, $sformatf("Unexpected read at 0x%0h", t.a_addr))
      endcase
    end
    predictions.write(p);
  endfunction
endclass
