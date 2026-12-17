// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Count successful reads only while the common checker is running for one view.
// In particular, the writes preceding a reset cannot satisfy this guard.
class uart16550_read_counter extends uvm_reg_cbs;
  `uvm_object_utils(uart16550_read_counter)
  `uvm_object_new
  int unsigned reads;

  virtual task post_read(uvm_reg_item rw);
    if (rw.status == UVM_IS_OK) reads++;
  endtask
endclass

virtual class uart16550_csr_vseq extends uart16550_base_vseq;
  `uvm_object_new

  pure virtual function csr_base_seq make_seq(dv_base_reg_block model);

  virtual task run_common(csr_base_seq seq, dv_base_reg_block model);
    seq.models.push_back(model);
    seq.external_checker = 0;  // Common sequences predict writes and compare reads themselves.
    seq.start(null);
    csr_utils_pkg::wait_no_outstanding_access();
  endtask

  virtual task prepare_view(dv_base_reg_block model);
    reset_dut();
    if (model == cfg.dl_ral) csr_wr(LCR, 8'h83);
  endtask

  task run_view(dv_base_reg_block model);
    csr_base_seq seq = make_seq(model);
    uart16550_read_counter counter = uart16550_read_counter::type_id::create("counter");
    uvm_reg regs[$];
    prepare_view(model);
    model.get_registers(regs);
    foreach (regs[i]) uvm_reg_cb::add(regs[i], counter);
    run_common(seq, model);
    foreach (regs[i]) uvm_reg_cb::delete(regs[i], counter);
    `uvm_info(`gfn, $sformatf("%s on %s: %0d reads", seq.get_name(), model.get_name(),
                              counter.reads), UVM_LOW)
    `DV_CHECK_GT(counter.reads, 0,
                 $sformatf("No RAL reads during %s on %s", seq.get_name(), model.get_name()))
  endtask

  virtual task body();
    csr_excl_item excl = cfg.main_ral.get_excl_item();
    // Writes to RBR/IIR would hit THR/FCR. DLAB must stay fixed even during reset setup.
    excl.add_excl(cfg.main_ral.rbr.get_full_name(), CsrExclWrite, CsrAllTests);
    excl.add_excl(cfg.main_ral.iir.get_full_name(), CsrExclWrite, CsrAllTests);
    excl.add_excl(cfg.main_ral.lcr.dlab.get_full_name(), CsrExclWrite, CsrAllTests);
    run_view(cfg.main_ral);
    run_view(cfg.dl_ral);
  endtask
endclass

class uart16550_csr_hw_reset_vseq extends uart16550_csr_vseq;
  `uvm_object_utils(uart16550_csr_hw_reset_vseq)
  `uvm_object_new

  // Set fields that generic writes must avoid. Observe reset before any bank selection.
  virtual task body();
    reset_dut();
    csr_wr(IIR_FCR, 8'h01);
    csr_rd(IIR_FCR);
    csr_wr(IER, 8'h02); // ETBEI
    csr_rd(IER);
    csr_wr(MCR, 8'h10); // LOOP
    csr_rd(MCR);
    csr_wr(LCR, 8'h83); // DLAB
    csr_rd(LCR);
    reset_dut();
    csr_rd(LCR);
    csr_rd(IIR_FCR);
    csr_rd(IER);
    csr_rd(MCR);
    super.body();
  endtask

  virtual task prepare_view(dv_base_reg_block model);
    csr_write_seq writes = csr_write_seq::type_id::create("writes_before_reset");
    super.prepare_view(model);
    run_common(writes, model);
    super.prepare_view(model);
  endtask

  virtual function csr_base_seq make_seq(dv_base_reg_block model);
    return csr_hw_reset_seq::type_id::create("hw_reset");
  endfunction
endclass

class uart16550_csr_rw_vseq extends uart16550_csr_vseq;
  `uvm_object_utils(uart16550_csr_rw_vseq)
  `uvm_object_new

  virtual function csr_base_seq make_seq(dv_base_reg_block model);
    return csr_rw_seq::type_id::create("rw");
  endfunction
endclass

class uart16550_csr_bit_bash_vseq extends uart16550_csr_vseq;
  `uvm_object_utils(uart16550_csr_bit_bash_vseq)
  `uvm_object_new

  virtual function csr_base_seq make_seq(dv_base_reg_block model);
    return csr_bit_bash_seq::type_id::create("bit_bash");
  endfunction
endclass

class uart16550_csr_aliasing_vseq extends uart16550_csr_vseq;
  `uvm_object_utils(uart16550_csr_aliasing_vseq)
  `uvm_object_new

  virtual function csr_base_seq make_seq(dv_base_reg_block model);
    // Mocha's csr_aliasing_seq already reads up to 100 CSRs after every write.
    // Both UART register banks are smaller than that limit.
    return csr_aliasing_seq::type_id::create("aliasing");
  endfunction
endclass
