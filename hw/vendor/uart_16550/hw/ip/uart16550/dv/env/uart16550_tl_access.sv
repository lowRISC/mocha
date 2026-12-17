// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Shared by directed sequences and all frontdoors, including concurrent CSR accesses.
class uart16550_tl_access extends uvm_object;
  `uvm_object_utils(uart16550_tl_access)
  `uvm_object_new

  virtual clk_rst_if clk_rst_vif;
  tl_sequencer tl_sequencer_h;
  local semaphore tl_lock = new(1);

  // Serialize raw and RAL traffic; every request has a bounded response wait.
  virtual task tl_access(bit write, bit [31:0] addr, bit [31:0] wdata,
                         output bit [31:0] rdata, output bit error,
                         input bit [3:0] byte_en = 4'hf);
    tl_host_single_seq#() seq = tl_host_single_seq#()::type_id::create("seq");
    tl_lock.get(1);
    seq.min_req_delay          = 0;
    seq.max_req_delay          = 0;
    seq.control_addr_alignment = 1;
    seq.control_rand_size      = 1;
    seq.control_rand_opcode    = 1;
    `DV_CHECK_RANDOMIZE_WITH_FATAL(seq,
        write  == local::write;
        addr   == local::addr;
        data   == local::wdata;
        mask   == local::byte_en;
        size   == 2;
        opcode == (!local::write ? tlul_pkg::Get :
                   (local::byte_en == 4'hf ? tlul_pkg::PutFullData : tlul_pkg::PutPartialData));)
    fork begin : isolation_fork
      fork
        seq.start(tl_sequencer_h);
        begin
          clk_rst_vif.wait_clks(TlTimeoutClks);
          `uvm_fatal(`gfn, $sformatf("No TL-UL response within %0d clocks (addr 0x%02x)",
                                     TlTimeoutClks, addr))
        end
      join_any
      disable fork;
    end join
    error = seq.rsp.d_error !== 1'b0;
    if (error) begin
      `uvm_error(`gfn, $sformatf("d_error on %s of addr 0x%02x", write ? "write" : "read", addr))
    end
    rdata = seq.rsp.d_data;
    tl_lock.put(1);
  endtask

endclass
