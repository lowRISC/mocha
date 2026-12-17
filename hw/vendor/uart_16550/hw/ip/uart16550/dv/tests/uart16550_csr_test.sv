// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class uart16550_csr_hw_reset_test extends uart16550_base_test;
  `uvm_component_utils(uart16550_csr_hw_reset_test)
  `uvm_component_new

  virtual function uart16550_base_vseq make_vseq();
    return uart16550_csr_hw_reset_vseq::type_id::create("hw_reset");
  endfunction
endclass

class uart16550_csr_rw_test extends uart16550_base_test;
  `uvm_component_utils(uart16550_csr_rw_test)
  `uvm_component_new

  virtual function uart16550_base_vseq make_vseq();
    return uart16550_csr_rw_vseq::type_id::create("rw");
  endfunction
endclass

class uart16550_csr_bit_bash_test extends uart16550_base_test;
  `uvm_component_utils(uart16550_csr_bit_bash_test)
  `uvm_component_new

  virtual function uart16550_base_vseq make_vseq();
    return uart16550_csr_bit_bash_vseq::type_id::create("bit_bash");
  endfunction
endclass

class uart16550_csr_aliasing_test extends uart16550_base_test;
  `uvm_component_utils(uart16550_csr_aliasing_test)
  `uvm_component_new

  virtual function uart16550_base_vseq make_vseq();
    return uart16550_csr_aliasing_vseq::type_id::create("aliasing");
  endfunction
endclass

class uart16550_csr_banking_test extends uart16550_base_test;
  `uvm_component_utils(uart16550_csr_banking_test)
  `uvm_component_new

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    cfg.expected_tx = 5;
    cfg.expected_rx = 1;
  endfunction

  virtual function uart16550_base_vseq make_vseq();
    return uart16550_csr_banking_vseq::type_id::create("banking");
  endfunction
endclass
