// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Debug module testbench with the parameters of u_riscv_debug_module in top_chip_system: a JTAG
// agent drives the TAP, an AXI subordinate agent answers the host port and an AXI manager agent
// drives the device port
module tb;
  import uvm_pkg::*;
  import jtag_agent_pkg::*;
  import riscv_debug_module_env_pkg::*;
  import riscv_debug_module_test_pkg::*;

  `include "uvm_macros.svh"

  // The CVA6 configuration of the AXI adapter, built as top_chip_system.sv builds it
  function automatic config_pkg::cva6_cfg_t build_cva6_config(
      config_pkg::cva6_user_cfg_t CVA6UserCfg);
    config_pkg::cva6_user_cfg_t cfg = CVA6UserCfg;
    // Extensions
    cfg.RVZiCond                    = bit'(0);
    cfg.CvxifEn                     = bit'(0);
    // Memory map
    cfg.DmBaseAddress               = top_pkg::DebugMemBase;
    cfg.HaltAddress                 = dm::HaltAddress;
    cfg.ExceptionAddress            = dm::ExceptionAddress;
    cfg.NrExecuteRegionRules        = unsigned'(4);
    cfg.ExecuteRegionAddrBase       = 1024'({top_pkg::DRAMBase,
                                             top_pkg::DebugMemBase,
                                             top_pkg::SRAMBase,
                                             top_pkg::RomCtrlMemBase});
    cfg.ExecuteRegionLength         = 1024'({top_pkg::DRAMUsableLength,
                                             top_pkg::DebugMemLength,
                                             top_pkg::SRAMLength,
                                             top_pkg::RomCtrlMemLength});
    cfg.NrCachedRegionRules         = unsigned'(1);
    cfg.CachedRegionAddrBase        = 1024'({top_pkg::DRAMBase});
    cfg.CachedRegionLength          = 1024'({top_pkg::DRAMUsableLength});
    return build_config_pkg::build_config(cfg);
  endfunction : build_cva6_config

  localparam config_pkg::cva6_cfg_t CVA6Cfg = build_cva6_config(cva6_config_pkg::cva6_cfg);

  wire clk;
  wire rst_n;
  wire [NumPins-1:0] pins;
  wire td_o;
  wire td_en_o;

  top_pkg::axi_req_t      host_req;
  top_pkg::axi_resp_t     host_resp;
  top_pkg::axi_dev_req_t  dev_req;
  top_pkg::axi_dev_resp_t dev_resp;

  clk_rst_if clk_rst_if (.clk(clk), .rst_n(rst_n));
  jtag_if jtag_if ();
  pins_if #(NumPins) pins_if (.pins(pins));

  riscv_debug_module #(
    .CVA6Cfg (CVA6Cfg     ),
    .XLen    (CVA6Cfg.XLEN)
  ) dut (
    .clk_i             (clk                  ),
    .rst_ni            (rst_n                ),
    .debug_en_i        (pins[PinDebugEnI]    ),
    .debug_en_o        (pins[PinDebugEnO]    ),
    .tck_i             (jtag_if.tck          ),
    .tms_i             (jtag_if.tms          ),
    .td_i              (jtag_if.tdi          ),
    .td_o              (td_o                 ),
    .td_en_o           (td_en_o              ),
    .trst_ni           (jtag_if.trst_n       ),
    .axi_host_req_o    (host_req             ),
    .axi_host_resp_i   (host_resp            ),
    .axi_device_req_i  (dev_req              ),
    .axi_device_resp_o (dev_resp             ),
    .ndmreset_req_o    (pins[PinNdmresetReqO]),
    .ndmreset_ack_i    (pins[PinNdmresetAckI]),
    .debug_req_o       (pins[PinDebugReqO]   ),
    .testmode_i        (pins[PinTestmodeI]   ),
    .test_rst_ni       (pins[PinTestRstNI]   )
  );

  // The debugger sees TDO only while the DUT drives it. The DUT drives it on the falling edge of
  // TCK while the TAP shifts, so the debugger samples a known, driven bit on each rising edge of a
  // shift state (debug-system.md "JTAG"). The TAP state comes from TMS, as the agent monitor
  // tracks it, and the check runs before the two-state copy of the agent loses a Z or an X.
  assign jtag_if.tdo = td_en_o ? td_o : 1'bz;

  jtag_fsm_state_e tap_state;

  always_ff @(posedge jtag_if.tck or negedge jtag_if.trst_n) begin
    if (!jtag_if.trst_n) begin
      tap_state <= JtagResetState;
    end else begin
      case (tap_state)
        JtagResetState:     tap_state <= jtag_if.tms ? JtagResetState : JtagIdleState;
        JtagIdleState:      tap_state <= jtag_if.tms ? JtagSelectDrState : JtagIdleState;
        JtagSelectDrState:  tap_state <= jtag_if.tms ? JtagSelectIrState : JtagCaptureDrState;
        JtagCaptureDrState: tap_state <= jtag_if.tms ? JtagExit1DrState : JtagShiftDrState;
        JtagShiftDrState:   tap_state <= jtag_if.tms ? JtagExit1DrState : JtagShiftDrState;
        JtagExit1DrState:   tap_state <= jtag_if.tms ? JtagUpdateDrState : JtagPauseDrState;
        JtagPauseDrState:   tap_state <= jtag_if.tms ? JtagExit2DrState : JtagPauseDrState;
        JtagExit2DrState:   tap_state <= jtag_if.tms ? JtagUpdateDrState : JtagShiftDrState;
        JtagUpdateDrState:  tap_state <= jtag_if.tms ? JtagSelectDrState : JtagIdleState;
        JtagSelectIrState:  tap_state <= jtag_if.tms ? JtagResetState : JtagCaptureIrState;
        JtagCaptureIrState: tap_state <= jtag_if.tms ? JtagExit1IrState : JtagShiftIrState;
        JtagShiftIrState:   tap_state <= jtag_if.tms ? JtagExit1IrState : JtagShiftIrState;
        JtagExit1IrState:   tap_state <= jtag_if.tms ? JtagUpdateIrState : JtagPauseIrState;
        JtagPauseIrState:   tap_state <= jtag_if.tms ? JtagExit2IrState : JtagPauseIrState;
        JtagExit2IrState:   tap_state <= jtag_if.tms ? JtagUpdateIrState : JtagShiftIrState;
        JtagUpdateIrState:  tap_state <= jtag_if.tms ? JtagSelectDrState : JtagIdleState;
        default:            tap_state <= JtagResetState;
      endcase
    end
  end

  // The sideband fields of the AXI requests of the host port and of the responses of the device
  // port are known with their VALID: the protocol assertions leave them out
  HostAwSidebandKnown_A:
    assert property (@(posedge clk) disable iff (!rst_n)
                     host_req.aw_valid |-> !$isunknown({host_req.aw.prot, host_req.aw.qos,
                                                        host_req.aw.region, host_req.aw.atop,
                                                        host_req.aw.user}))
    else `uvm_error("tb", "A sideband field of AW on the host port is unknown")
  // AWATOP holds while AW waits for READY (AXI A3.2.1): the VIP interface carries no ATOP, so its
  // stability assertions cannot see it
  HostAwAtopStable_A:
    assert property (@(posedge clk) disable iff (!rst_n)
                     (host_req.aw_valid && !host_resp.aw_ready) |=> $stable(host_req.aw.atop))
    else `uvm_error("tb", "AWATOP changed while AW waited for READY on the host port")
  HostArSidebandKnown_A:
    assert property (@(posedge clk) disable iff (!rst_n)
                     host_req.ar_valid |-> !$isunknown({host_req.ar.prot, host_req.ar.qos,
                                                        host_req.ar.region, host_req.ar.user}))
    else `uvm_error("tb", "A sideband field of AR on the host port is unknown")
  HostWUserKnown_A:
    assert property (@(posedge clk) disable iff (!rst_n)
                     host_req.w_valid |-> !$isunknown(host_req.w.user))
    else `uvm_error("tb", "WUSER on the host port is unknown")
  DevBUserKnown_A:
    assert property (@(posedge clk) disable iff (!rst_n)
                     dev_resp.b_valid |-> !$isunknown(dev_resp.b.user))
    else `uvm_error("tb", "BUSER on the device port is unknown")
  DevRUserKnown_A:
    assert property (@(posedge clk) disable iff (!rst_n)
                     dev_resp.r_valid |-> !$isunknown(dev_resp.r.user))
    else `uvm_error("tb", "RUSER on the device port is unknown")

  TdoDrivenWhileShifting_A:
    assert property (@(posedge jtag_if.tck) disable iff (!jtag_if.trst_n || !pins[PinDebugEnO])
                     (tap_state inside {JtagShiftDrState, JtagShiftIrState}) |->
                     (td_en_o === 1'b1 && !$isunknown(td_o)))
    else `uvm_error("tb", "TDO is not driven with a known value while the TAP shifts")

  // The TDO enable is known at every rising edge of TCK, and TDO known while it is enabled, the
  // disabled debug included (V1 output knownness)
  TdoEnableKnown_A:
    assert property (@(posedge jtag_if.tck) disable iff (!jtag_if.trst_n) !$isunknown(td_en_o))
    else `uvm_error("tb", "td_en_o is unknown")
  TdoKnownWhileEnabled_A:
    assert property (@(posedge jtag_if.tck) disable iff (!jtag_if.trst_n)
                     td_en_o === 1'b1 |-> !$isunknown(td_o))
    else `uvm_error("tb", "TDO is unknown while td_en_o is high")

  axi_vip_if #(
    .req_t     (top_pkg::axi_req_t        ),
    .resp_t    (top_pkg::axi_resp_t       ),
    .IdWidth   (top_pkg::AxiIdWidth       ),
    .AddrWidth (top_pkg::AxiAddrWidth     ),
    .DataWidth (top_pkg::AxiDataWidth     ),
    .UserWidth (top_pkg::AxiUserWidth     ),
    .IfMode    (axi_agent_pkg::Subordinate),
    .CfgScope  ("*.env.m_sys_agent"       )
  ) u_host_axi_vip_if (
    .clk_i  (clk  ),
    .rst_ni (rst_n)
  );
  assign u_host_axi_vip_if.axi_req = host_req;
  assign host_resp                 = u_host_axi_vip_if.axi_resp;

  axi_vip_if #(
    .req_t     (top_pkg::axi_dev_req_t ),
    .resp_t    (top_pkg::axi_dev_resp_t),
    .IdWidth   (top_pkg::AxiDevIdWidth ),
    .AddrWidth (top_pkg::AxiAddrWidth  ),
    .DataWidth (top_pkg::AxiDataWidth  ),
    .UserWidth (top_pkg::AxiUserWidth  ),
    .IfMode    (axi_agent_pkg::Manager ),
    .CfgScope  ("*.env.m_hart_agent"   )
  ) u_dev_axi_vip_if (
    .clk_i  (clk  ),
    .rst_ni (rst_n)
  );
  assign dev_req                   = u_dev_axi_vip_if.axi_req;
  assign u_dev_axi_vip_if.axi_resp = dev_resp;

  // The generated image of the debug ROM, the reference of the ROM reads. The wrapper places the
  // debug module above address 0, so the module uses the ROM with two scratch registers.
  debug_rom u_debug_rom_ref (
    .clk_i   (clk  ),
    .rst_ni  (rst_n),
    .req_i   (1'b0 ),
    .addr_i  ('0   ),
    .rdata_o (     )
  );

  initial begin
    rom_image_t rom_image = new[u_debug_rom_ref.RomSize];

    // The image is a continuous assignment, which settles at time zero after the initial blocks
    // have started. The watchdog of the test does not exist yet, so the wait is bounded here.
    fork : isolation_fork
      begin
        fork
          wait (!$isunknown(u_debug_rom_ref.mem));
          begin
            #1us;
            `uvm_fatal("tb", "The debug ROM image is still unknown after 1 us")
          end
        join_any
        disable fork;
      end
    join
    foreach (rom_image[i]) begin
      rom_image[i] = u_debug_rom_ref.mem[i];
    end

    clk_rst_if.set_active();
    // The hart agent leaves its idle channels unknown, as the AXI contract allows. The request
    // register of the device port adapter asserts every bit of a request known, the write data of
    // a read included, so that one assertion is off here.
    // TODO(lowRISC/mocha#978): turn it back on once the adapter no longer checks that data.
    $assertoff(0, tb.dut.u_dm_device_axi_to_mem.i_axi_to_detailed_mem.i_mem_to_banks.gen_reqs[0]
                  .i_ft_reg.DataKnown_A);
    // The control inputs hold their inactive values until a sequence drives them
    pins_if.set_pulldown_en((1 << PinDebugEnI) | (1 << PinNdmresetAckI) | (1 << PinTestmodeI));
    pins_if.set_pullup_en(1 << PinTestRstNI);
    // Hold the TAP in reset until a sequence takes JTAG
    jtag_if.assert_test_reset();

    uvm_config_db#(virtual clk_rst_if)::set(null, "*", "clk_rst_vif", clk_rst_if);
    uvm_config_db#(virtual pins_if #(NumPins))::set(null, "*", "pins_vif", pins_if);
    uvm_config_db#(virtual jtag_if)::set(null, "*.env.m_jtag_agent*", "vif", jtag_if);
    uvm_config_db#(bit [63:0])::set(null, "*", "dm_base_addr", top_pkg::DebugMemBase);
    uvm_config_db#(rom_image_t)::set(null, "*", "rom_image", rom_image);
    run_test();
  end
endmodule : tb
