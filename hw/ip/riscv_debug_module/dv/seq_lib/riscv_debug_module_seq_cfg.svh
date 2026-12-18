// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Knobs that shape the stimulus of a whole run. riscv_debug_module_main_test creates them through
// the factory, randomizes them once, so that each seed gets its own session, and hands them to
// riscv_debug_module_main_vseq. A test that runs the main sequence replaces this class with a
// derived one whose constraints narrow the knobs. The scoreboard and the coverage never read them.
class riscv_debug_module_seq_cfg extends uvm_object;
  `uvm_object_utils(riscv_debug_module_seq_cfg)

  // The number of halt and resume rounds, of system bus rounds, each a write, a read of the same
  // bytes and a read of other bytes, and of non-debug module resets
  rand int unsigned num_halt_rounds;
  rand int unsigned num_sba_rounds;
  rand int unsigned num_ndmresets;

  // The largest system bus access size, and the address range of the accesses, below 4 GiB.
  // 64-bit accesses and addresses above 32 bits wait for the SBA monitor to support sbdata1 and
  // sbaddress1.
  rand sba_access_size_e sba_max_size;
  rand bit [31:0]        sba_addr_lo;
  rand bit [31:0]        sba_addr_hi;

  // The longest wait of the hart before it answers a request, of the system before it acknowledges
  // a reset, and of the debugger with ndmreset held, in clock cycles
  rand int unsigned hart_delay_max;
  rand int unsigned ack_delay_max;
  rand int unsigned ndmreset_hold_max;

  // The longest latency of a system bus response, in cycles
  rand int unsigned sys_latency_max;

  constraint num_c {
    num_halt_rounds inside {[1:8]};
    num_sba_rounds inside {[1:32]};
    num_ndmresets inside {[1:4]};
  }

  constraint sba_c {
    sba_max_size inside {SbaAccessSize8b, SbaAccessSize16b, SbaAccessSize32b};
    sba_addr_lo < sba_addr_hi;
    sba_addr_hi - sba_addr_lo >= 64;
  }

  constraint delay_c {
    hart_delay_max <= 100;
    ack_delay_max <= 100;
    ndmreset_hold_max <= 100;
    sys_latency_max <= 20;
  }

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : riscv_debug_module_seq_cfg


function riscv_debug_module_seq_cfg::new(string name = "");
  super.new(name);
endfunction : new

function string riscv_debug_module_seq_cfg::convert2string();
  return $sformatf({"%0d halt rounds, %0d system bus rounds of up to %0s at 0x%0h to 0x%0h, %0d ",
                    "ndmresets, hart delay up to %0d, ack delay up to %0d, ndmreset held up to ",
                    "%0d, system bus latency up to %0d cycles"},
                   num_halt_rounds, num_sba_rounds, sba_max_size.name(), sba_addr_lo, sba_addr_hi,
                   num_ndmresets, hart_delay_max, ack_delay_max, ndmreset_hold_max,
                   sys_latency_max);
endfunction : convert2string
