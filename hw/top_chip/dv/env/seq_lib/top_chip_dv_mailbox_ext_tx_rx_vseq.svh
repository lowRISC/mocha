// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Virtual sequence for the chip-level external mailbox test
//
// The AXI manager agent on the external mailbox port sends ext_to_cpu_msg, which SW reads on the
// CPU side and compares with its copy of the symbol. SW then sends cpu_to_ext_msg back. The read
// threshold of the external port makes mailbox_ext_irq_o rise once the whole reply waits for the
// agent, which then reads the reply and compares it with the symbol.
class top_chip_dv_mailbox_ext_tx_rx_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_mailbox_ext_tx_rx_vseq)

  // Words in each message, one per entry of a mailbox FIFO (MAILBOX_FIFO_DEPTH in SW)
  localparam int unsigned MsgWords = 3;

  // Message the agent sends to SW, written to the ext_to_cpu_msg SW symbol
  protected rand bit [63:0] ext_to_cpu_msg[MsgWords];

  // Message SW sends back to the agent, written to the cpu_to_ext_msg SW symbol
  protected rand bit [63:0] cpu_to_ext_msg[MsgWords];

  // Set once the agent has read the whole reply and found it intact
  protected bit reply_checked;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();
  // Check that a SW pass came with the whole reply on the external port
  //
  // SW passes as soon as it has written its reply, so the agent may still be reading it.
  extern task post_start();

  // Methods extending base methods from top_chip_dv_base_vseq
  extern virtual task dut_init(string reset_kind = "HARD");

  // Class specific methods

  // Send ext_to_cpu_msg to SW, wait for mailbox_ext_irq_o, then read the reply and check it
  extern local task exchange_messages();

  // Lay out the words of a message as they sit in memory, least significant byte first
  extern local function void msg_to_bytes(bit [63:0] msg[MsgWords], output bit [7:0] bytes[]);
endclass : top_chip_dv_mailbox_ext_tx_rx_vseq


function top_chip_dv_mailbox_ext_tx_rx_vseq::new(string name = "");
  super.new(name);
endfunction : new

task top_chip_dv_mailbox_ext_tx_rx_vseq::body();
  super.body();

  // Fork the exchange so that body() returns at once, for the reason given in
  // top_chip_dv_uart_tx_rx_vseq::body()
  fork
    exchange_messages();
  join_none
endtask : body

task top_chip_dv_mailbox_ext_tx_rx_vseq::post_start();
  super.post_start();

  if (cfg.sw_test_status_vif.sw_test_status == SwTestStatusPassed) begin
    `DV_WAIT(reply_checked, "SW passed but the agent did not read its whole reply")
  end
endtask : post_start

task top_chip_dv_mailbox_ext_tx_rx_vseq::dut_init(string reset_kind = "HARD");
  bit [7:0] bytes[];

  super.dut_init(reset_kind);

  msg_to_bytes(ext_to_cpu_msg, bytes);
  sw_symbol_backdoor_overwrite("ext_to_cpu_msg", bytes);
  msg_to_bytes(cpu_to_ext_msg, bytes);
  sw_symbol_backdoor_overwrite("cpu_to_ext_msg", bytes);
endtask : dut_init

task top_chip_dv_mailbox_ext_tx_rx_vseq::exchange_messages();
  mailbox_reg_block ral = cfg.mailbox_ext_ral;

  // SW does not flush the mailbox, but wait for it to be in the test so that the message only
  // goes out once SW is ready to read it
  `DV_WAIT(cfg.sw_test_status_vif.sw_test_status == SwTestStatusInTest)

  // Raise the interrupt once the read FIFO holds more than MsgWords - 1 words, so once the whole
  // reply has arrived
  csr_wr(.ptr(ral.rirqt.rirqt), .value(MsgWords - 1), .predict(1'b1));
  csr_wr(.ptr(ral.irqen.rtirq), .value(1'b1), .predict(1'b1));
  `DV_CHECK_EQ(cfg.mailbox_ext_irq_vif.sample_pin(), 1'b0,
               "mailbox_ext_irq_o is high before SW has sent anything")

  `uvm_info(`gfn, $sformatf("Sending %0d words to SW", MsgWords), UVM_LOW)
  foreach (ext_to_cpu_msg[i]) begin
    csr_wr(.ptr(ral.mboxw), .value(ext_to_cpu_msg[i]));
  end

  `DV_WAIT(cfg.mailbox_ext_irq_vif.pins[0] === 1'b1,
           "mailbox_ext_irq_o did not rise for the reply from SW")
  `uvm_info(`gfn, "mailbox_ext_irq_o rose, reading the reply from SW", UVM_LOW)
  foreach (cpu_to_ext_msg[i]) begin
    uvm_reg_data_t word;
    csr_rd(.ptr(ral.mboxr), .value(word));
    `DV_CHECK_EQ(word, cpu_to_ext_msg[i], $sformatf("word %0d of the reply from SW", i))
  end

  // The interrupt status stays set once the read FIFO has drained, until the agent clears it
  `DV_CHECK_EQ(cfg.mailbox_ext_irq_vif.sample_pin(), 1'b1,
               "mailbox_ext_irq_o fell before the agent cleared its status")
  csr_wr(.ptr(ral.irqs.rtirq), .value(1'b1), .predict(1'b1));
  `DV_WAIT(cfg.mailbox_ext_irq_vif.pins[0] === 1'b0,
           "mailbox_ext_irq_o stayed high after the agent cleared its status")
  reply_checked = 1'b1;
endtask : exchange_messages

function void top_chip_dv_mailbox_ext_tx_rx_vseq::
  msg_to_bytes(bit [63:0] msg[MsgWords], output bit [7:0] bytes[]);
  bytes = new[MsgWords * 8];
  foreach (msg[i]) begin
    for (int unsigned j = 0; j < 8; j++) begin
      bytes[i * 8 + j] = msg[i][j * 8 +: 8];
    end
  end
endfunction : msg_to_bytes
