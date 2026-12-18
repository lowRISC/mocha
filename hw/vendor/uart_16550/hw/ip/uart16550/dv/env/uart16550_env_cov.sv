// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

`uvm_analysis_imp_decl(_cov_tx)
`uvm_analysis_imp_decl(_cov_rx)

// Functional coverage of the register accesses and of the characters on the serial pins
//
// The environment builds it when cfg.en_cov is set. It takes the completed register accesses from
// the TL-UL monitor through its analysis export and the characters from the UART monitor, so it
// works the same in a passive environment.
class uart16550_env_cov extends uvm_subscriber #(tl_seq_item);
  `uvm_component_utils(uart16550_env_cov)

  // Characters on the serial output, from the UART monitor
  uvm_analysis_imp_cov_tx #(uart_item, uart16550_env_cov) tx_imp;
  // Characters on the serial input, from the UART monitor
  uvm_analysis_imp_cov_rx #(uart_item, uart16550_env_cov) rx_imp;

  // LCR.DLAB as the last successful write to LCR left it
  //
  // It selects the registers at offsets 0x0 and 0x4.
  local bit lcr_dlab;

  // Each register offset, read and written, and the two banked offsets in each DLAB view
  //
  // An access with a_mask[0] clear changes no register, so it only counts in masked_cp.
  covergroup reg_access_cg with function sample (bit [31:0] offset, bit is_write, bit dlab,
                                                 bit effective);
    option.per_instance = 1;
    offset_cp: coverpoint offset iff (effective) {
      bins rbr_thr = {RBR_THR};
      bins ier     = {IER};
      bins iir_fcr = {IIR_FCR};
      bins lcr     = {LCR};
      bins mcr     = {MCR};
      bins lsr     = {LSR};
      bins msr     = {MSR};
      bins scr     = {SCR};
    }
    banked_cp: coverpoint offset iff (effective) {
      bins rbr_thr_dll = {RBR_THR};
      bins ier_dlm     = {IER};
    }
    write_cp: coverpoint is_write;
    dlab_cp: coverpoint dlab;
    masked_cp: coverpoint is_write iff (!effective) {
      bins masked_read  = {1'b0};
      bins masked_write = {1'b1};
    }
    offset_write_cross: cross offset_cp, write_cp;
    banked_write_dlab_cross: cross banked_cp, write_cp, dlab_cp;
  endgroup : reg_access_cg

  // The values of the characters transmitted and received
  covergroup char_cg with function sample (bit rx, bit [7:0] data);
    option.per_instance = 1;
    dir_cp: coverpoint rx {
      bins tx = {1'b0};
      bins rx = {1'b1};
    }
    data_cp: coverpoint data {
      bins all_zero = {8'h00};
      bins all_one  = {8'hff};
      bins others   = {[8'h01:8'hfe]};
    }
    dir_data_cross: cross dir_cp, data_cp;
  endgroup : char_cg

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);

  // Methods extending base methods from uvm_subscriber

  // Sample a completed register access, and follow the writes to LCR.DLAB
  //
  // Accesses that returned an error are not sampled.
  extern function void write(tl_seq_item t);

  // Class specific methods

  // Return to the DLAB view of the reset value of LCR
  //
  // Called by the environment on each reset.
  extern function void reset();

  // Sample a character on the serial output
  extern function void write_cov_tx(uart_item item);

  // Sample a character on the serial input
  extern function void write_cov_rx(uart_item item);
endclass : uart16550_env_cov


function uart16550_env_cov::new(string name, uvm_component parent);
  super.new(name, parent);
  reg_access_cg = new();
  reg_access_cg.set_inst_name({get_full_name(), ".reg_access_cg"});
  char_cg = new();
  char_cg.set_inst_name({get_full_name(), ".char_cg"});
endfunction : new

function void uart16550_env_cov::build_phase(uvm_phase phase);
  super.build_phase(phase);
  tx_imp = new("tx_imp", this);
  rx_imp = new("rx_imp", this);
endfunction : build_phase

function void uart16550_env_cov::write(tl_seq_item t);
  bit [31:0] offset = t.a_addr & 32'h1f;
  bit is_write = t.a_opcode != tlul_pkg::Get;

  if (t.d_error !== 1'b0) begin
    return;
  end
  reg_access_cg.sample(offset, is_write, lcr_dlab, t.a_mask[0]);
  if (is_write && t.a_mask[0] && offset == LCR) begin
    lcr_dlab = t.a_data[7];
  end
endfunction : write

function void uart16550_env_cov::reset();
  lcr_dlab = 1'b0;
endfunction : reset

function void uart16550_env_cov::write_cov_tx(uart_item item);
  char_cg.sample(1'b0, item.data);
endfunction : write_cov_tx

function void uart16550_env_cov::write_cov_rx(uart_item item);
  char_cg.sample(1'b1, item.data);
endfunction : write_cov_rx
