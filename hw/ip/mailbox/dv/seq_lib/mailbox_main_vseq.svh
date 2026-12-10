// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The constrained-random mailbox stimulus. Each round sends one message, or one each way at the
// same time. For each message, mailbox_sender_seq writes it on one port while mailbox_receiver_seq
// reads it on the other, so the two meet only through the mailbox. In some rounds the receiver
// starts late, once its sender has found the FIFO full or sent the whole message. After each round,
// the sequence reads STATUS on both ports for the scoreboard to check.
//
// m_seq_cfg holds the knobs of the run, which the test hands over before the sequence starts.
// plan() randomizes every message of the run from them before the first access.
class mailbox_main_vseq extends mailbox_base_vseq;
  `uvm_object_utils(mailbox_main_vseq)

  // Knobs of the run, set by the test
  mailbox_seq_cfg m_seq_cfg;

  // The messages of each round, in order, made by plan()
  protected mailbox_seq_item m_plan[$][$];

  // plan() has run
  local bit m_planned;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods
  // Pick the rounds of the run and randomize their messages from the knobs
  //
  // body() calls it unless the test already has, which lets the test read num_words_from() before
  // the sequence starts.
  extern function void plan();

  // Return the number of words that the planned messages send from port
  extern function int unsigned num_words_from(mailbox_port_e port);

  // Return the rounds of the run in random order, with as many of each kind and with late receivers
  // as the knobs ask for
  extern protected function void pick_rounds(output mailbox_round_t rounds[$]);

  // Return a message from sender for a round with late receivers or not, randomized from the knobs
  extern protected function mailbox_seq_item randomize_msg(mailbox_port_e sender,
                                                           bit late_receiver);

  // Run the sender and the receiver of msg at the same time, or the receiver late
  extern protected task run_msg(mailbox_seq_item msg);

  // Read STATUS on each port
  extern protected task read_status();

  // Start seq on the register block of port, as a child of this sequence
  extern protected task start_on_port(mailbox_base_seq seq, mailbox_port_e port);

  // Return pct percent of num, rounded to the nearest integer
  extern local function int unsigned share(int unsigned num, int unsigned pct);
endclass : mailbox_main_vseq


function mailbox_main_vseq::new(string name = "");
  super.new(name);
endfunction : new

task mailbox_main_vseq::body();
  `DV_CHECK_FATAL(m_seq_cfg != null, "The test has not handed over m_seq_cfg")
  if (!m_planned) begin
    plan();
  end
  foreach (m_plan[i]) begin
    if (m_plan[i].size() == 1) begin
      run_msg(m_plan[i][0]);
    end else begin
      fork
        begin : first_msg
          run_msg(m_plan[i][0]);
        end : first_msg
        begin : second_msg
          run_msg(m_plan[i][1]);
        end : second_msg
      join
    end
    read_status();
  end
endtask : body

function void mailbox_main_vseq::plan();
  mailbox_round_t rounds[$];

  `DV_CHECK_FATAL(m_seq_cfg != null, "The test has not handed over m_seq_cfg")
  pick_rounds(rounds);
  m_plan.delete();
  foreach (rounds[i]) begin
    mailbox_seq_item msgs[$];

    if (rounds[i].kind != RoundFromExt) begin
      msgs.push_back(randomize_msg(PortMain, rounds[i].late_receiver));
    end
    if (rounds[i].kind != RoundFromMain) begin
      msgs.push_back(randomize_msg(PortExt, rounds[i].late_receiver));
    end
    m_plan.push_back(msgs);
  end
  m_planned = 1'b1;
endfunction : plan

function int unsigned mailbox_main_vseq::num_words_from(mailbox_port_e port);
  int unsigned num_words = 0;

  foreach (m_plan[i, j]) begin
    if (m_plan[i][j].m_sender == port) begin
      num_words += m_plan[i][j].m_words.size();
    end
  end
  return num_words;
endfunction : num_words_from

function void mailbox_main_vseq::pick_rounds(output mailbox_round_t rounds[$]);
  int unsigned num_both    = share(m_seq_cfg.num_rounds, m_seq_cfg.both_ways_pct);
  int unsigned num_single  = m_seq_cfg.num_rounds - num_both;
  int unsigned num_main    = share(num_single, m_seq_cfg.main_sender_pct);
  int unsigned late_both   = share(num_both, m_seq_cfg.late_receiver_pct);
  int unsigned late_single = share(num_single, m_seq_cfg.late_receiver_pct);
  int unsigned singles[$];

  rounds.delete();
  repeat (num_both) begin
    rounds.push_back('{kind: RoundBothWays, late_receiver: 1'b0});
  end
  repeat (num_main) begin
    rounds.push_back('{kind: RoundFromMain, late_receiver: 1'b0});
  end
  repeat (num_single - num_main) begin
    rounds.push_back('{kind: RoundFromExt, late_receiver: 1'b0});
  end

  // The late receivers of each kind: the first both-ways rounds, and single rounds picked at random
  for (int unsigned i = 0; i < late_both; i++) begin
    rounds[i].late_receiver = 1'b1;
  end
  for (int unsigned i = num_both; i < rounds.size(); i++) begin
    singles.push_back(i);
  end
  singles.shuffle();
  for (int unsigned i = 0; i < late_single; i++) begin
    rounds[singles[i]].late_receiver = 1'b1;
  end
  rounds.shuffle();
endfunction : pick_rounds

function mailbox_seq_item mailbox_main_vseq::randomize_msg(mailbox_port_e sender,
                                                           bit late_receiver);
  mailbox_seq_item msg = mailbox_seq_item::type_id::create("msg");

  // A late receiver lets the sender find the FIFO full only if the message is longer than the FIFO
  `DV_CHECK_RANDOMIZE_WITH_FATAL(msg,
    m_sender == local::sender;
    m_late_receiver == local::late_receiver;
    m_words.size() inside {[local::m_seq_cfg.min_words:local::m_seq_cfg.max_words]};
    (m_late_receiver && local::m_seq_cfg.max_words > MailboxDepth) ->
        m_words.size() > MailboxDepth;)
  `uvm_info(`gfn, {"Message: ", msg.convert2string()}, UVM_MEDIUM)
  return msg;
endfunction : randomize_msg

task mailbox_main_vseq::run_msg(mailbox_seq_item msg);
  mailbox_sender_seq   sender   = mailbox_sender_seq::type_id::create("sender");
  mailbox_receiver_seq receiver = mailbox_receiver_seq::type_id::create("receiver");
  bit                  sent     = 1'b0;

  sender.m_item   = msg;
  receiver.m_item = msg;
  fork
    begin : send
      start_on_port(sender, msg.m_sender);
      sent = 1'b1;
    end : send
    begin : receive
      // The FIFO is empty at the start of a round, so a late receiver lets the sender read STATUS
      // with FULL set, or send the whole message, before any word leaves the FIFO
      if (msg.m_late_receiver) begin
        wait (sent || sender.m_found_full);
      end
      start_on_port(receiver, mailbox_port_e'(1 - msg.m_sender));
    end : receive
  join
endtask : run_msg

task mailbox_main_vseq::read_status();
  foreach (cfg.ral[i]) begin
    mailbox_status_seq status;

    status = mailbox_status_seq::type_id::create("status");
    start_on_port(status, mailbox_port_e'(i));
  end
endtask : read_status

task mailbox_main_vseq::start_on_port(mailbox_base_seq seq, mailbox_port_e port);
  seq.m_ral         = cfg.ral[port];
  seq.m_clk_rst_vif = cfg.clk_rst_vif;
  seq.start(null, this);
endtask : start_on_port

function int unsigned mailbox_main_vseq::share(int unsigned num, int unsigned pct);
  return (num * pct + 50) / 100;
endfunction : share
