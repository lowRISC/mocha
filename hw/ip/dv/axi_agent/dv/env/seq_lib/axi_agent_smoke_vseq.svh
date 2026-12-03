// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Test configuration-only responses with INCR, WRAP and FIXED bursts, narrow and unaligned
// transfers, INCR bursts ending at 4KB boundaries, and 17- and 256-beat INCR bursts.

class axi_agent_smoke_vseq extends axi_agent_base_vseq;
  `uvm_object_utils(axi_agent_smoke_vseq)

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern task body();

  // Class specific methods

  // Write and read back 17- and 256-beat INCR bursts (AMBA AXI H.c A3.4.1), using the widest
  // transfers that fit within one window page
  extern protected task long_bursts();
endclass : axi_agent_smoke_vseq


function axi_agent_smoke_vseq::new(string name = "");
  super.new(name);
endfunction : new

task axi_agent_smoke_vseq::long_bursts();
  int unsigned lens[2] = '{16, 255};
  addr_t       num_pages = (cfg.m_addr_hi - cfg.m_addr_lo + 1) / 4096;

  foreach (lens[i]) begin
    axi_agent_rand_req req = new_req();
    int unsigned       size = $clog2(cfg.m_data_width / 8);
    int unsigned       bytes;
    axi_transfer_seq   wr, rd;

    while (((lens[i] + 1) << size) > 4096) begin
      size--;
    end
    bytes = (lens[i] + 1) << size;

    req.m_addr  = cfg.m_addr_lo + 4096 * $urandom_range(0, num_pages - 1) +
                  ($urandom_range(0, (4096 - bytes) >> size) << size);
    req.m_len   = lens[i];
    req.m_size  = size;
    req.m_burst = BurstIncr;
    req.m_lock  = 1'b0;
    wait_ready();
    send(req, 1'b1, wr);
    wait_ready();
    send(req, 1'b0, rd);
  end
endtask : long_bursts

task axi_agent_smoke_vseq::body();
  long_bursts();
  super.body();
endtask : body
