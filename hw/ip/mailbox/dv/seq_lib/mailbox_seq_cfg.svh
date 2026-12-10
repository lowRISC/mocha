// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs that shape the stimulus of a whole run. mailbox_main_test creates them through the factory,
// randomizes them once, so that each seed gets its own mix of messages, and hands them to
// mailbox_main_vseq, which randomizes each message from them. A test that runs mailbox_main_vseq
// replaces this class with a derived one whose constraints narrow the knobs. The scoreboard and the
// coverage never read them.
//
// mailbox_main_vseq rounds each share to the nearest round.
class mailbox_seq_cfg extends uvm_object;
  `uvm_object_utils(mailbox_seq_cfg)

  // Number of rounds in the run. A round sends one message, or one each way at the same time.
  rand int unsigned num_rounds;

  // Percentage of the rounds that send one message each way
  rand int unsigned both_ways_pct;

  // Percentage of the other rounds whose message the main port sends. The external port sends the
  // rest.
  rand int unsigned main_sender_pct;

  // Percentage of the rounds of each kind, both ways or not, whose receivers start only once their
  // sender has found the FIFO full or sent its whole message. The messages of these rounds are
  // longer than the FIFO when max_words allows it.
  rand int unsigned late_receiver_pct;

  // Range of the message lengths in words
  rand int unsigned min_words;
  rand int unsigned max_words;

  constraint num_rounds_c {
    num_rounds inside {[1:20]};
  }

  constraint pct_c {
    both_ways_pct <= 100;
    main_sender_pct <= 100;
    late_receiver_pct <= 100;
  }

  constraint words_c {
    min_words >= 1;
    min_words <= max_words;
    max_words <= 4 * MailboxDepth;
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : mailbox_seq_cfg


function mailbox_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new

function string mailbox_seq_cfg::convert2string();
  return $sformatf({"%0d rounds, %0d%% both ways, %0d%% of the others from port main, %0d%% with ",
                    "late receivers, messages of %0d to %0d words"},
                   num_rounds, both_ways_pct, main_sender_pct, late_receiver_pct, min_words,
                   max_words);
endfunction : convert2string
