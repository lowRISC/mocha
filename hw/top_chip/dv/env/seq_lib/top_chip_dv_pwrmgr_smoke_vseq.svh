// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Virtual sequence for the chip-level power manager smoke test
//
// SW checks the pwrmgr registers. The vseq checks the boot: when the reset is released, rom_ctrl
// must report the ROM check not done and pwrmgr must hold fetch_en Off. pwrmgr must then set
// fetch_en On, and only once rom_ctrl reports the check done and good.
class top_chip_dv_pwrmgr_smoke_vseq extends top_chip_dv_base_vseq;
  `uvm_object_utils(top_chip_dv_pwrmgr_smoke_vseq)

  // Standard SV/UVM methods
  extern function new(string name = "");
  // Check that pwrmgr sets fetch_en On only once the ROM check has passed, then run the base body
  //
  // The check comes first because the base body waits for SW to enter the test when
  // do_uart_tx_log is set, which is long after fetch_en goes On.
  extern task body();
endclass : top_chip_dv_pwrmgr_smoke_vseq


function top_chip_dv_pwrmgr_smoke_vseq::new(string name = "");
  super.new(name);
endfunction : new

task top_chip_dv_pwrmgr_smoke_vseq::body();
  // Whether rom_ctrl reported the ROM check done and good at the last sample before fetch_en left
  // Off
  bit rom_check_passed;

  `DV_CHECK_CASE_EQ(cfg.rom_check_vif.fetch_en_i, lc_ctrl_pkg::Off,
                    "fetch_en was not Off when the reset was released")
  `DV_CHECK_CASE_EQ(cfg.rom_check_vif.pwrmgr_data_i.done, prim_mubi_pkg::MuBi4False,
                    "rom_ctrl reported the ROM check done when the reset was released")

  // Sample on falling clock edges, away from the rising edges on which both blocks update their
  // outputs, so that a fetch_en that goes On on the edge on which done rises is still seen as
  // early. pwrmgr runs on the IO clock and rom_ctrl on the main clock, and top_chip_system takes
  // both from the chip clock that sys_clk_vif drives.
  `DV_SPINWAIT(
      while (cfg.rom_check_vif.fetch_en_i === lc_ctrl_pkg::Off) begin
        rom_check_passed = cfg.rom_check_vif.pwrmgr_data_i.done === prim_mubi_pkg::MuBi4True &&
                           cfg.rom_check_vif.pwrmgr_data_i.good === prim_mubi_pkg::MuBi4True;
        cfg.sys_clk_vif.wait_n_clks(1);
      end,
      "pwrmgr never enabled CVA6 fetches")

  `DV_CHECK_CASE_EQ(cfg.rom_check_vif.fetch_en_i, lc_ctrl_pkg::On,
                    "pwrmgr moved fetch_en from Off to a value other than On")
  `DV_CHECK(rom_check_passed,
            "pwrmgr enabled CVA6 fetches before rom_ctrl reported a good ROM check")

  super.body();
endtask : body
