// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Description: entropy_src top level wrapper file

`include "prim_assert.sv"


module entropy_src
  import entropy_src_pkg::*;
  import entropy_src_reg_pkg::*;
  import prim_mubi_pkg::mubi8_t;
#(
  parameter logic [NumAlerts-1:0] AlertAsyncOn    = {NumAlerts{1'b1}},
  // Number of cycles a differential skew is tolerated on the alert signal
  parameter int unsigned AlertSkewCycles          = 1,
  parameter int RngBusWidth                       = 4,
  parameter int RngBusBitSelWidth                 = 2,
  parameter int HealthTestWindowWidth             = 18,
  parameter int EsFifoDepth                       = 3,
  parameter int DistrFifoDepth                    = 3,
  parameter bit Stub                              = 1'b0
) (
  input logic clk_i,
  input logic rst_ni,

  // Bus Interface
  input  tlul_pkg::tl_h2d_t tl_i,
  output tlul_pkg::tl_d2h_t tl_o,

  // OTP Interface
  // SEC_CM: INTERSIG.MUBI
  input  mubi8_t otp_en_entropy_src_fw_read_i,
  // SEC_CM: INTERSIG.MUBI
  input  mubi8_t otp_en_entropy_src_fw_over_i,

  // RNG Interface
  output logic rng_fips_o,

  // Entropy Interface
  input  entropy_src_hw_if_req_t entropy_src_hw_if_i,
  output entropy_src_hw_if_rsp_t entropy_src_hw_if_o,

  // RNG Interface
  output logic                   entropy_src_rng_enable_o,
  input  logic                   entropy_src_rng_valid_i,
  input  logic [RngBusWidth-1:0] entropy_src_rng_bits_i,

  // External Health Test Interface
  output logic                             entropy_src_xht_valid_o,
  output logic [RngBusWidth-1:0]           entropy_src_xht_bits_o,
  output logic [RngBusBitSelWidth-1:0]     entropy_src_xht_bit_sel_o,
  output logic [HealthTestWindowWidth-1:0] entropy_src_xht_health_test_window_o,
  output entropy_src_xht_meta_req_t        entropy_src_xht_meta_o,
  input  entropy_src_xht_meta_rsp_t        entropy_src_xht_meta_i,

  // Alerts
  input  prim_alert_pkg::alert_rx_t [NumAlerts-1:0] alert_rx_i,
  output prim_alert_pkg::alert_tx_t [NumAlerts-1:0] alert_tx_o,

  // Interrupts
  output logic    intr_es_entropy_valid_o,
  output logic    intr_es_health_test_failed_o,
  output logic    intr_es_observe_fifo_ready_o,
  output logic    intr_es_fatal_err_o
);

  // For a data width of N, there are 2^N buckets in the bucket health test, each with its own
  // counter. To make this health test scale reasonably well with `RngBusWidth`, we limit the bucket
  // health test to 4 bit. If `RngBusWidth` is larger than 4, the bucket health test gets
  // instantiated multiple times, once per 4 bit.
  localparam int BucketHtDataWidth = bucket_ht_data_width(RngBusWidth);
  localparam int NumBuckets = 2**BucketHtDataWidth; // bucket health test bin count
  localparam int unsigned NumBucketHtInst = num_bucket_ht_inst(RngBusWidth);

  // Register interface supports up to 256-bit wide noise source bus widths. Ensure the that the
  // parameter does not exceed that limit.
  `ASSERT_INIT(RngBusBitWidthMaxValue_A, RngBusWidth <= 256)
  // The IP needs to define both RngBusWidth, RngBusBitSelWidth, and HealthTestWindowWidth, although
  // the last two are derived from the first. This is needed to allow topgen to pick up the widths
  // for interfaces IP-level interfaces based on these parameters.
  `ASSERT_INIT(RngBusBitSelWidthSameAsComputed_A,
               RngBusBitSelWidth == prim_util_pkg::vbits(RngBusWidth))
  `ASSERT_INIT(HealthTestWindowWidthSameAsComputed_A,
               HealthTestWindowWidth == 16 + prim_util_pkg::vbits(RngBusWidth))

  // common signals
  entropy_src_hw2reg_t hw2reg;
  entropy_src_reg2hw_t reg2hw;
  logic [NumAlerts-1:0] alert_test;
  logic [NumAlerts-1:0] alert;

  // core signals
  logic core_rst_n;
  entropy_src_hw2reg_t core_hw2reg;
  entropy_src_hw_if_rsp_t core_entropy_hw_if;
  logic core_rng_enable;
  entropy_src_xht_meta_req_t core_xht_meta;
  logic core_xht_valid;
  logic [RngBusWidth-1:0] core_xht_bits;
  logic [RngBusBitSelWidth-1:0] core_xht_bit_sel;
  logic [HealthTestWindowWidth-1:0] core_xht_health_test_window;
  logic core_intr_es_entropy_valid;
  logic core_intr_es_health_test_failed;
  logic core_intr_es_observe_fifo_ready;
  logic core_intr_es_fatal_err;
  logic [NumAlerts-1:0] core_alert_test;
  logic [NumAlerts-1:0] core_alert;

  //stub signals
  localparam int StubLfsrWidth = 64;
  localparam int Copies = CSRNG_BUS_WIDTH / StubLfsrWidth;
  entropy_src_hw2reg_t stub_hw2reg;
  entropy_src_hw_if_rsp_t stub_entropy_hw_if;
  logic stub_es_valid;
  logic [NumAlerts-1:0] stub_alert_test;
  logic [NumAlerts-1:0] stub_alert;
  logic [StubLfsrWidth-1:0] stub_lfsr_value;
  logic stub_rng_enable;
  logic stub_intr_es_entropy_valid;
  logic stub_intr_es_health_test_failed;
  logic stub_intr_es_observe_fifo_ready;
  logic stub_intr_es_fatal_err;

  ///////////////////////////
  // Selecting between core and stub
  ///////////////////////////

  assign hw2reg                               = Stub ? stub_hw2reg        : core_hw2reg;
  assign core_rst_n                           = Stub ? '0                 : rst_ni;
  assign entropy_src_hw_if_o                  = Stub ? stub_entropy_hw_if : core_entropy_hw_if;
  assign entropy_src_rng_enable_o             = Stub ? stub_rng_enable    : core_rng_enable;
  assign entropy_src_xht_valid_o              = Stub ? '0                 : core_xht_valid;
  assign entropy_src_xht_bits_o               = Stub ? '0                 : core_xht_bits;
  assign entropy_src_xht_bit_sel_o            = Stub ? '0                 : core_xht_bit_sel;
  assign entropy_src_xht_health_test_window_o = Stub ? '0                 :
                                                       core_xht_health_test_window;
  assign entropy_src_xht_meta_o               = Stub ? '0                 : core_xht_meta;
  assign intr_es_entropy_valid_o              = Stub ? stub_intr_es_entropy_valid :
                                                       core_intr_es_entropy_valid;
  assign intr_es_health_test_failed_o         = Stub ? stub_intr_es_health_test_failed :
                                                       core_intr_es_health_test_failed;
  assign intr_es_observe_fifo_ready_o         = Stub ? stub_intr_es_observe_fifo_ready :
                                                       core_intr_es_observe_fifo_ready;
  assign intr_es_fatal_err_o                  = Stub ? stub_intr_es_fatal_err :
                                                       core_intr_es_fatal_err;
  assign alert_test                           = Stub ? stub_alert_test    : core_alert_test;
  assign alert                                = Stub ? stub_alert         : core_alert;

  ///////////////////////////
  // core entropy operation
  ///////////////////////////

  logic [NumAlerts-1:0] intg_err_alert;
  assign intg_err_alert[0] = 1'b0;

  // SEC_CM: CONFIG.REGWEN
  // SEC_CM: TILE_LINK.BUS.INTEGRITY

  entropy_src_reg_top u_reg (
    .clk_i,
    .rst_ni,
    .tl_i,
    .tl_o,
    .reg2hw,
    .hw2reg(hw2reg),
    .intg_err_o(intg_err_alert[1]) // Assign this alert to the fatal alert index.
  );

  // The core is not instantiated in the stub: its hardened prims are DONT_TOUCH on Xilinx, so
  // holding it in reset would leave most of it in the netlist.
  if (!Stub) begin : gen_full
  entropy_src_core #(
    .RngBusWidth(RngBusWidth),
    .RngBusBitSelWidth(RngBusBitSelWidth),
    .HealthTestWindowWidth(HealthTestWindowWidth),
    .EsFifoDepth(EsFifoDepth),
    .DistrFifoDepth(DistrFifoDepth),
    .BucketHtDataWidth(BucketHtDataWidth),
    .NumBucketHtInst(NumBucketHtInst)
  ) u_entropy_src_core (
    .clk_i,
    .rst_ni(core_rst_n),
    .reg2hw,
    .hw2reg(core_hw2reg),

    .otp_en_entropy_src_fw_read_i(otp_en_entropy_src_fw_read_i),
    .otp_en_entropy_src_fw_over_i(otp_en_entropy_src_fw_over_i),
    .rng_fips_o,

    .entropy_src_hw_if_o(core_entropy_hw_if),
    .entropy_src_hw_if_i,

    .entropy_src_xht_valid_o(core_xht_valid),
    .entropy_src_xht_bits_o(core_xht_bits),
    .entropy_src_xht_bit_sel_o(core_xht_bit_sel),
    .entropy_src_xht_meta_o(core_xht_meta),
    .entropy_src_xht_health_test_window_o(core_xht_health_test_window),
    .entropy_src_xht_meta_i,

    .entropy_src_rng_enable_o(core_rng_enable),
    .entropy_src_rng_valid_i,
    .entropy_src_rng_bits_i,

    .recov_alert_o(core_alert[0]),
    .fatal_alert_o(core_alert[1]),

    .recov_alert_test_o(core_alert_test[0]),
    .fatal_alert_test_o(core_alert_test[1]),

    .intr_es_entropy_valid_o(core_intr_es_entropy_valid),
    .intr_es_health_test_failed_o(core_intr_es_health_test_failed),
    .intr_es_observe_fifo_ready_o(core_intr_es_observe_fifo_ready),
    .intr_es_fatal_err_o(core_intr_es_fatal_err)
  );
  end else begin : gen_stub
    assign core_hw2reg                     = '0;
    assign rng_fips_o                      = 1'b0;
    assign core_entropy_hw_if              = '0;
    assign core_xht_valid                  = 1'b0;
    assign core_xht_bits                   = '0;
    assign core_xht_bit_sel                = '0;
    assign core_xht_meta                   = '0;
    assign core_xht_health_test_window     = '0;
    assign core_rng_enable                 = 1'b0;
    assign core_alert                      = '0;
    assign core_alert_test                 = '0;
    assign core_intr_es_entropy_valid      = 1'b0;
    assign core_intr_es_health_test_failed = 1'b0;
    assign core_intr_es_observe_fifo_ready = 1'b0;
    assign core_intr_es_fatal_err          = 1'b0;
    // Inputs only the core uses.
    logic unused_core_inputs;
    assign unused_core_inputs = ^{core_rst_n, reg2hw, otp_en_entropy_src_fw_read_i,
                                  otp_en_entropy_src_fw_over_i, entropy_src_hw_if_i,
                                  entropy_src_xht_meta_i};
  end

  ///////////////////////////
  // stub entropy operation
  ///////////////////////////

  // The stub keeps the register interface and the software-visible behaviour of the real block,
  // without the health tests, the conditioner or the FIFOs:
  // - REGWEN reads 0 while the module is enabled (and when SW_REGUPD is cleared).
  // - Interrupts go through prim_intr_hw, so INTR_ENABLE, INTR_TEST and INTR_STATE work. Only
  //   es_entropy_valid has a hardware event; the others can be raised with INTR_TEST.
  // - A word is available in ENTROPY_DATA from enable onwards. In boot-time mode (FIPS_ENABLE
  //   false) the stub stops after StubBootWords reads, one 384-bit seed, as the real block does;
  //   in FIPS mode it keeps going.
  // - The noise source is enabled while the module is, and its bits are XORed into the LFSR, so
  //   the output is never worse than the noise source.
  // - Alerts are raised only by ALERT_TEST.
  // The stub output is NOT conditioned or health tested and must not be used for security.
  assign stub_alert = '0;
  assign stub_entropy_hw_if = '{
    es_ack:  '1,
    es_bits:  {Copies{stub_lfsr_value}},
    es_fips: '1
  };

  import prim_mubi_pkg::mubi4_t;
  import prim_mubi_pkg::mubi4_test_true_strict;
  import prim_mubi_pkg::mubi4_test_false_loose;

  mubi4_t mubi_module_en;
  assign mubi_module_en  = mubi4_t'(reg2hw.module_enable.q);
  assign stub_es_valid = mubi4_test_true_strict(mubi_module_en);

  if (Stub) begin : gen_stub_entropy_src
    localparam int unsigned StubBootWords = 12;
    localparam int unsigned StubCntW = prim_util_pkg::vbits(StubBootWords + 1);

    logic stub_fips_en, stub_data_reg_en, stub_data_rd, stub_word_avail;
    logic [StubCntW-1:0] stub_rd_cnt_q, stub_rd_cnt_d;
    logic stub_intr_entropy_valid_de, stub_intr_entropy_valid_d;
    logic stub_intr_health_test_failed_de, stub_intr_health_test_failed_d;
    logic stub_intr_observe_fifo_ready_de, stub_intr_observe_fifo_ready_d;
    logic stub_intr_fatal_err_de, stub_intr_fatal_err_d;

    assign stub_fips_en     = mubi4_test_true_strict(mubi4_t'(reg2hw.conf.fips_enable.q));
    assign stub_data_reg_en =
        mubi4_test_true_strict(mubi4_t'(reg2hw.conf.entropy_data_reg_enable.q));
    assign stub_data_rd     = stub_es_valid && reg2hw.entropy_data.re;
    assign stub_rng_enable  = stub_es_valid;

    // Count the ENTROPY_DATA reads since enable; saturates at StubBootWords.
    always_comb begin
      stub_rd_cnt_d = stub_rd_cnt_q;
      if (!stub_es_valid) begin
        stub_rd_cnt_d = '0;
      end else if (stub_data_rd && (stub_rd_cnt_q != StubCntW'(StubBootWords))) begin
        stub_rd_cnt_d = stub_rd_cnt_q + 1'b1;
      end
    end

    always_ff @(posedge clk_i or negedge rst_ni) begin
      if (!rst_ni) begin
        stub_rd_cnt_q <= '0;
      end else begin
        stub_rd_cnt_q <= stub_rd_cnt_d;
      end
    end

    assign stub_word_avail = stub_es_valid && stub_data_reg_en &&
                             (stub_fips_en || (stub_rd_cnt_q != StubCntW'(StubBootWords)));

    prim_lfsr #(
      .LfsrDw(StubLfsrWidth),
      .EntropyDw(RngBusWidth),
      .StateOutDw(StubLfsrWidth)
    ) u_prim_lfsr (
      .clk_i          (clk_i),
      .rst_ni         (rst_ni),
      .seed_en_i      ('0),
      .seed_i         ('0),
      .lfsr_en_i      (stub_es_valid),
      .entropy_i      (entropy_src_rng_valid_i ? entropy_src_rng_bits_i : '0),
      .state_o        (stub_lfsr_value)
    );

    always_comb begin
      stub_hw2reg = '0;

      // Writes to the configuration registers are locked while the module is enabled.
      stub_hw2reg.regwen.de = 1'b1;
      stub_hw2reg.regwen.d  = reg2hw.sw_regupd.q && mubi4_test_false_loose(mubi_module_en);

      stub_hw2reg.fw_ov_rd_data.d = stub_lfsr_value[31:0];
      stub_hw2reg.entropy_data.d = stub_word_avail ? stub_lfsr_value[31:0] : '0;
      stub_hw2reg.debug_status.main_sm_idle.d = 1'b1;
      stub_hw2reg.main_sm_state.d = entropy_src_main_sm_pkg::Idle;

      stub_hw2reg.intr_state.es_entropy_valid.de      = stub_intr_entropy_valid_de;
      stub_hw2reg.intr_state.es_entropy_valid.d       = stub_intr_entropy_valid_d;
      stub_hw2reg.intr_state.es_health_test_failed.de = stub_intr_health_test_failed_de;
      stub_hw2reg.intr_state.es_health_test_failed.d  = stub_intr_health_test_failed_d;
      stub_hw2reg.intr_state.es_observe_fifo_ready.de = stub_intr_observe_fifo_ready_de;
      stub_hw2reg.intr_state.es_observe_fifo_ready.d  = stub_intr_observe_fifo_ready_d;
      stub_hw2reg.intr_state.es_fatal_err.de          = stub_intr_fatal_err_de;
      stub_hw2reg.intr_state.es_fatal_err.d           = stub_intr_fatal_err_d;
    end

    prim_intr_hw #(
      .Width(1)
    ) u_stub_intr_hw_es_entropy_valid (
      .clk_i                  (clk_i),
      .rst_ni                 (rst_ni),
      .event_intr_i           (stub_word_avail),
      .reg2hw_intr_enable_q_i (reg2hw.intr_enable.es_entropy_valid.q),
      .reg2hw_intr_test_q_i   (reg2hw.intr_test.es_entropy_valid.q),
      .reg2hw_intr_test_qe_i  (reg2hw.intr_test.es_entropy_valid.qe),
      .reg2hw_intr_state_q_i  (reg2hw.intr_state.es_entropy_valid.q),
      .hw2reg_intr_state_de_o (stub_intr_entropy_valid_de),
      .hw2reg_intr_state_d_o  (stub_intr_entropy_valid_d),
      .intr_o                 (stub_intr_es_entropy_valid)
    );

    prim_intr_hw #(
      .Width(1)
    ) u_stub_intr_hw_es_health_test_failed (
      .clk_i                  (clk_i),
      .rst_ni                 (rst_ni),
      .event_intr_i           (1'b0),
      .reg2hw_intr_enable_q_i (reg2hw.intr_enable.es_health_test_failed.q),
      .reg2hw_intr_test_q_i   (reg2hw.intr_test.es_health_test_failed.q),
      .reg2hw_intr_test_qe_i  (reg2hw.intr_test.es_health_test_failed.qe),
      .reg2hw_intr_state_q_i  (reg2hw.intr_state.es_health_test_failed.q),
      .hw2reg_intr_state_de_o (stub_intr_health_test_failed_de),
      .hw2reg_intr_state_d_o  (stub_intr_health_test_failed_d),
      .intr_o                 (stub_intr_es_health_test_failed)
    );

    prim_intr_hw #(
      .Width(1)
    ) u_stub_intr_hw_es_observe_fifo_ready (
      .clk_i                  (clk_i),
      .rst_ni                 (rst_ni),
      .event_intr_i           (1'b0),
      .reg2hw_intr_enable_q_i (reg2hw.intr_enable.es_observe_fifo_ready.q),
      .reg2hw_intr_test_q_i   (reg2hw.intr_test.es_observe_fifo_ready.q),
      .reg2hw_intr_test_qe_i  (reg2hw.intr_test.es_observe_fifo_ready.qe),
      .reg2hw_intr_state_q_i  (reg2hw.intr_state.es_observe_fifo_ready.q),
      .hw2reg_intr_state_de_o (stub_intr_observe_fifo_ready_de),
      .hw2reg_intr_state_d_o  (stub_intr_observe_fifo_ready_d),
      .intr_o                 (stub_intr_es_observe_fifo_ready)
    );

    prim_intr_hw #(
      .Width(1)
    ) u_stub_intr_hw_es_fatal_err (
      .clk_i                  (clk_i),
      .rst_ni                 (rst_ni),
      .event_intr_i           (1'b0),
      .reg2hw_intr_enable_q_i (reg2hw.intr_enable.es_fatal_err.q),
      .reg2hw_intr_test_q_i   (reg2hw.intr_test.es_fatal_err.q),
      .reg2hw_intr_test_qe_i  (reg2hw.intr_test.es_fatal_err.qe),
      .reg2hw_intr_state_q_i  (reg2hw.intr_state.es_fatal_err.q),
      .hw2reg_intr_state_de_o (stub_intr_fatal_err_de),
      .hw2reg_intr_state_d_o  (stub_intr_fatal_err_d),
      .intr_o                 (stub_intr_es_fatal_err)
    );

    assign stub_alert_test[0] = reg2hw.alert_test.recov_alert.q &&
                                reg2hw.alert_test.recov_alert.qe;
    assign stub_alert_test[1] = reg2hw.alert_test.fatal_alert.q &&
                                reg2hw.alert_test.fatal_alert.qe;
  end else begin : gen_stub_tieoff
    assign stub_hw2reg = '0;
    assign stub_lfsr_value = '0;
    assign stub_rng_enable = 1'b0;
    assign stub_alert_test = '0;
    assign stub_intr_es_entropy_valid = 1'b0;
    assign stub_intr_es_health_test_failed = 1'b0;
    assign stub_intr_es_observe_fifo_ready = 1'b0;
    assign stub_intr_es_fatal_err = 1'b0;
    logic unused_stub_es_valid;
    assign unused_stub_es_valid = stub_es_valid;
  end

  ///////////////////////////
  // Alert generation
  ///////////////////////////
  for (genvar i = 0; i < NumAlerts; i++) begin : gen_alert_tx
    prim_alert_sender #(
      .AsyncOn(AlertAsyncOn[i]),
      .SkewCycles(AlertSkewCycles),
      .IsFatal(i)
    ) u_prim_alert_sender (
      .clk_i,
      .rst_ni,
      .alert_test_i  ( alert_test[i]                 ),
      .alert_req_i   ( alert[i] || intg_err_alert[i] ),
      .alert_ack_o   (                               ),
      .alert_state_o (                               ),
      .alert_rx_i    ( alert_rx_i[i]                 ),
      .alert_tx_o    ( alert_tx_o[i]                 )
    );
  end

  // Outputs should have a known value after reset
  `ASSERT_KNOWN(TlDValidKnownO_A, tl_o.d_valid)
  `ASSERT_KNOWN(TlAReadyKnownO_A, tl_o.a_ready)
  `ASSERT_KNOWN_IF(TlDOpcodeKnownO_A, tl_o.d_opcode, tl_o.d_valid)
  `ASSERT_KNOWN_IF(TlDParamKnownO_A, tl_o.d_param, tl_o.d_valid)
  `ASSERT_KNOWN_IF(TlDSizeKnownO_A, tl_o.d_size, tl_o.d_valid)
  `ASSERT_KNOWN_IF(TlDSourceKnownO_A, tl_o.d_source, tl_o.d_valid)
  `ASSERT_KNOWN_IF(TlDSinkKnownO_A, tl_o.d_sink, tl_o.d_valid)
  `ASSERT_KNOWN_IF(TlDErrorKnownO_A, tl_o.d_error, tl_o.d_valid)
  `ASSERT_KNOWN_IF(TlDUserKnownO_A, tl_o.d_user, tl_o.d_valid)
  `ASSERT_KNOWN_IF(TlDDataKnownO_A, tl_o.d_data, tl_o.d_valid)

  // Entropy Interface
  `ASSERT_KNOWN(EsHwIfEsAckKnownO_A, entropy_src_hw_if_o.es_ack)
  `ASSERT_KNOWN_IF(EsHwIfEsBitsKnownO_A, entropy_src_hw_if_o.es_bits,
      entropy_src_hw_if_o.es_ack)
  `ASSERT_KNOWN_IF(EsHwIfEsFipsKnownO_A, entropy_src_hw_if_o.es_fips,
      entropy_src_hw_if_o.es_ack)

  // RNG Interface
  `ASSERT_KNOWN(EsRngEnableKnownO_A, entropy_src_rng_enable_o)
  `ASSERT_KNOWN(EsRngFipsKnownO_A, rng_fips_o)

  // External Health Test Interface
  `ASSERT_KNOWN_IF(EsXhtEntropyBitKnownO_A, entropy_src_xht_bits_o, entropy_src_xht_valid_o)
  `ASSERT_KNOWN(EsXhtEntropyBitValidKnownO_A, entropy_src_xht_valid_o)
  `ASSERT_KNOWN(EsXhtClearKnownO_A, entropy_src_xht_meta_o.clear)
  `ASSERT_KNOWN(EsXhtActiveKnownO_A, entropy_src_xht_meta_o.active)
  `ASSERT_KNOWN(EsXhtThreshHiKnownO_A, entropy_src_xht_meta_o.thresh_hi)
  `ASSERT_KNOWN(EsXhtThreshLoKnownO_A, entropy_src_xht_meta_o.thresh_lo)
  `ASSERT_KNOWN(EsXhtWindowKnownO_A, entropy_src_xht_meta_o.window_wrap_pulse)
  `ASSERT_KNOWN(EsXhtRngBitEnKnownO_A, entropy_src_xht_meta_o.rng_bit_en)
  `ASSERT_KNOWN(EsXhtThresholdScopeKnownO_A, entropy_src_xht_meta_o.threshold_scope)
  `ASSERT_KNOWN(EsXhtBitSelKnownO_A, entropy_src_xht_bit_sel_o)
  `ASSERT_KNOWN(EsXhtHealthTestWindowKnownO_A, entropy_src_xht_health_test_window_o)

  // Alerts
  `ASSERT_KNOWN(AlertTxKnownO_A, alert_tx_o)

  // Interrupts
  `ASSERT_KNOWN(IntrEsEntropyValidKnownO_A, intr_es_entropy_valid_o)
  `ASSERT_KNOWN(IntrEsHealthTestFailedKnownO_A, intr_es_health_test_failed_o)
  `ASSERT_KNOWN(IntrEsObserveFifoReadyKnownO_A, intr_es_observe_fifo_ready_o)
  `ASSERT_KNOWN(IntrEsFifoErrKnownO_A, intr_es_fatal_err_o)

  // The core's assertions apply only when it is instantiated.
  if (!Stub) begin : gen_full_asserts
  // prim_count alerts
  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck0_A,
    gen_full.u_entropy_src_core.u_prim_count_window_cntr,
    alert_tx_o[1])

  for (genvar sh = 0; sh < RngBusWidth; sh = sh+1) begin : gen_bit_cntrs
    `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck1_A,
      gen_full.u_entropy_src_core.u_entropy_src_adaptp_ht.gen_cntrs[sh].u_prim_count_test_cnt,
      alert_tx_o[1])
  end : gen_bit_cntrs

  for (genvar j = 0; j < NumBucketHtInst; j = j + 1) begin : gen_symbol_match_inst_loop
    for (genvar i = 0; i < NumBuckets; i = i + 1) begin : gen_symbol_match
    `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck_A,
      gen_full.u_entropy_src_core.gen_health_test[j].u_entropy_src_bucket_ht.gen_symbol_match[i].
      u_prim_count_bin_cntr, alert_tx_o[1])
    end : gen_symbol_match
  end : gen_symbol_match_inst_loop

  for (genvar sh = 0; sh < RngBusWidth; sh = sh+1) begin : gen_pair_cntrs
   `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck_A,
     gen_full.u_entropy_src_core.u_entropy_src_markov_ht.gen_cntrs[sh].u_prim_count_pair_cntr,
     alert_tx_o[1])
  end : gen_pair_cntrs

  for (genvar sh = 0; sh < RngBusWidth; sh = sh+1) begin : gen_rep_cntrs
   `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck_A,
     gen_full.u_entropy_src_core.u_entropy_src_repcnt_ht.gen_cntrs[sh].u_prim_count_rep_cntr,
     alert_tx_o[1])
  end : gen_rep_cntrs

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck7_A,
    gen_full.u_entropy_src_core.u_entropy_src_repcnts_ht.u_prim_count_rep_cntr,
    alert_tx_o[1])

  `ASSERT_PRIM_FSM_ERROR_TRIGGER_ALERT(CtrlMainFsmCheck_A,
    gen_full.u_entropy_src_core.u_entropy_src_main_sm.u_state_regs,
    alert_tx_o[1])

  `ASSERT_PRIM_FSM_ERROR_TRIGGER_ALERT(CtrlAckFsmCheck_A,
    gen_full.u_entropy_src_core.u_entropy_src_ack_sm.u_state_regs,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(PipelineDepthCheck_A,
    gen_full.u_entropy_src_core.u_prim_count_pipeline_depth, alert_tx_o[1])

  `ASSERT_PRIM_FSM_ERROR_TRIGGER_ALERT(SHA3FsmCheck_A,
    gen_full.u_entropy_src_core.u_sha3.u_state_regs, alert_tx_o[1])

  `ASSERT_PRIM_FSM_ERROR_TRIGGER_ALERT(KeccakRoundFsmCheck_A,
    gen_full.u_entropy_src_core.u_sha3.u_keccak.u_state_regs, alert_tx_o[1])

  `ASSERT_PRIM_FSM_ERROR_TRIGGER_ALERT(SHA3padFsmCheck_A,
    gen_full.u_entropy_src_core.u_sha3.u_pad.u_state_regs, alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(SentMsgCountCheck_A,
    gen_full.u_entropy_src_core.u_sha3.u_pad.u_sentmsg_count, alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(RoundCountCheck_A,
    gen_full.u_entropy_src_core.u_sha3.u_keccak.u_round_count, alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck8_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_repcnt.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck9_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_repcnts.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck10_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_adaptp_hi.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck11_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_adaptp_lo.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck12_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_bucket.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck13_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_markov_hi.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck14_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_markov_lo.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck15_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_extht_hi.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck16_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_extht_lo.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck17_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_any_alert_fails.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck18_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_repcnt_alert_fails.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck19_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_repcnts_alert_fails.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck20_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_adaptp_hi_alert_fails.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck21_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_adaptp_lo_alert_fails.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck22_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_bucket_alert_fails.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck23_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_markov_hi_alert_fails.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck24_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_markov_lo_alert_fails.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck25_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_extht_hi_alert_fails.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(CntAlertCheck26_A,
    gen_full.u_entropy_src_core.u_entropy_src_cntr_reg_extht_lo_alert_fails.u_prim_count_cntr_reg,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(EsrngFifoWptrCheck_A,
    gen_full.u_entropy_src_core.u_prim_fifo_sync_esrng.gen_normal_fifo.u_fifo_cnt.gen_secure_ptrs.u_wptr,
    alert_tx_o[1])
  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(EsrngFifoRptrCheck_A,
    gen_full.u_entropy_src_core.u_prim_fifo_sync_esrng.gen_normal_fifo.u_fifo_cnt.gen_secure_ptrs.u_rptr,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(DistrFifoWptrCheck_A,
    gen_full.u_entropy_src_core.u_prim_fifo_sync_distr.gen_normal_fifo.u_fifo_cnt.gen_secure_ptrs.u_wptr,
    alert_tx_o[1])
  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(DistrFifoRptrCheck_A,
    gen_full.u_entropy_src_core.u_prim_fifo_sync_distr.gen_normal_fifo.u_fifo_cnt.gen_secure_ptrs.u_rptr,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(ObserveFifoWptrCheck_A,
    gen_full.u_entropy_src_core.u_prim_fifo_sync_observe.gen_normal_fifo.u_fifo_cnt.gen_secure_ptrs.u_wptr,
    alert_tx_o[1])
  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(ObserveFifoRptrCheck_A,
    gen_full.u_entropy_src_core.u_prim_fifo_sync_observe.gen_normal_fifo.u_fifo_cnt.gen_secure_ptrs.u_rptr,
    alert_tx_o[1])

  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(EsfinalFifoWptrCheck_A,
    gen_full.u_entropy_src_core.u_prim_fifo_sync_esfinal.gen_normal_fifo.u_fifo_cnt.gen_secure_ptrs.u_wptr,
    alert_tx_o[1])
  `ASSERT_PRIM_COUNT_ERROR_TRIGGER_ALERT(EsfinalFifoRptrCheck_A,
    gen_full.u_entropy_src_core.u_prim_fifo_sync_esfinal.gen_normal_fifo.u_fifo_cnt.gen_secure_ptrs.u_rptr,
    alert_tx_o[1])
  end : gen_full_asserts

  // Alert assertions for reg_we onehot check
  `ASSERT_PRIM_REG_WE_ONEHOT_ERROR_TRIGGER_ALERT(RegWeOnehotCheck_A, u_reg, alert_tx_o[1])

endmodule
