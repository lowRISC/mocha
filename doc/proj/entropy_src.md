# Entropy source

The Entropy source in Mocha is imported from OpenTitan.
The documentation for the hardware IP block is located [in the vendored HW directory tree][block doc].
The block is parameterised for Mocha in [top_pkg.sv][top_pkg]: a 16-bit noise source bus, a 20-bit health test window, and entropy and distribution FIFO depths of 3 and 11 respectively.
The OTP firmware read and override controls are tied true, and the hardware entropy and external health test interfaces are unused, so entropy is consumed by firmware over TileLink.
The [vendor patches][patch] drop the `otp_ctrl_pkg` dependency from the core file, fix DV paths, add the missing output known assertions and backport an upstream DV reset fix; the logic is unchanged.

The rest of this document contains the design checklist for the Entropy source hardware IP block for the CHERI Mocha top.
For more details on the stages and the current state for each block, please refer to the [stages documentation][stages].

## Design sign-offs

### D1

The Entropy source used for D1 sign-off is the one imported from OpenTitan at revision [bf4a2b2][OpenTitan hash], where it was [signed off at D1][OpenTitan D1 sign-off].
The sign-off checklist items are described in the [D1 design sign-off checklist][D1 checklist].
This sign-off is based on commit [11ca7dd][d1-commit].

| Type          | Item                       | Status | Note/Collaterals |
|---------------|----------------------------|--------|------------------|
| Documentation | SPEC_COMPLETED             | Done   | [Entropy source specification][block doc].
| Documentation | CSR_DEFINED                | Done   | [Entropy source registers][registers].
| RTL           | CLKRST_CONNECTED           | Done   | Modules containing submodules checked: `entropy_src.sv`, `entropy_src_core.sv`, `entropy_src_reg_top.sv`, `entropy_src_cntr_reg.sv`, `entropy_src_ack_sm.sv`, `entropy_src_main_sm.sv` and the health test modules `entropy_src_repcnt_ht.sv`, `entropy_src_repcnts_ht.sv`, `entropy_src_adaptp_ht.sv`, `entropy_src_bucket_ht.sv` and `entropy_src_markov_ht.sv`, together with the conditioner modules `sha3.sv`, `sha3pad.sv`, `keccak_round.sv` and `keccak_2share.sv`. Modules without clocks and resets are confirmed to be purely combinational: `prim_buf`, `prim_subreg_ext`, `tlul_cmd_intg_chk`, `tlul_rsp_intg_gen`, `prim_slicer` in `sha3pad.sv` and `prim_sec_anchor_buf` in `keccak_round.sv`.
| RTL           | IP_TOP                     | Done   | This module is defined in `entropy_src.sv`.
| RTL           | IP_INSTANTIABLE            | Done   | It is instantiated in top chip system.
| RTL           | PHYSICAL_MACROS_DEFINED_80 | Done   | No memory macros or analogue components. The FIFO depths are fixed and the noise source is external to the block.
| RTL           | FUNC_IMPLEMENTED           | Done   | All functionality already implemented.
| RTL           | ASSERT_KNOWN_ADDED         | Done   | Output assertions are [here][output asserts] and cover every output.
| Code Quality  | LINT_SETUP                 | Done   | Verilator lint target with `-Wall` in `entropy_src.core` and in the top. The only warnings in the block are the rng_bit_sel width expansions in the health test modules and the core, and they [are waived][lint waivers].

### D2

*Checklist to be defined - see [stages.md][design stages].*

### D3

*Checklist to be defined - see [stages.md][design stages].*

## Verification sign-offs

### V1

All checklist items refer to the [V1 verification sign-off checklist][V1 checklist].
This sign-off is based on commit [`4c320ef`][v1-commit].

| Type          | Item                               | Status | Note/Collaterals |
|---------------|------------------------------------|--------|------------------|
| Documentation | DV_DOC_DRAFT_COMPLETED             | Done   | [Entropy source DV document][] describes the goals, testbench architecture, stimulus, coverage, and checking strategy |
| Documentation | TESTPLAN_COMPLETED                 | Done   | [Entropy source testplan][] defines the V1 smoke test and post-V1 firmware, RNG mode, health test, conditioning, interrupt, alert, error and stress testpoints |
| Testbench     | TB_TOP_CREATED                     | Done   | [tb.sv][] instantiates the clock and reset, CSRNG reset, TileLink, RNG, CSRNG hardware, external health test, OTP enable, interrupt and alert interfaces along with the Entropy source DUT |
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Done   | [entropy_src_bind.sv][] binds the TLUL protocol and CSR assertions; the Entropy source RTL checks that outputs are known after reset |
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | Waived | The conditioner reuses the SHA3 core from KMAC, which was verified through the OpenTitan sign-off of KMAC at V2S. The remaining submodules are shared OpenTitan primitives and TileLink adapters (`prim_fifo_sync`, `prim_packer_fifo`, `prim_count`, `tlul_adapter_reg`, etc.), unmodified in Mocha |
| Review        | DESIGN_SPEC_REVIEWED               | Done   | The specification was reviewed through the OpenTitan sign-off process, where the block reached V2S, and the [theory of operation][theory] was reviewed against the Mocha instantiation for this sign-off. It describes the noise source path, health tests, conditioner and firmware override correctly, but it is written for the OpenTitan configuration: Mocha has no CSRNG, OTP controller or alert handler, so the hardware entropy interface and the external health test interface are tied off, the OTP read and override enables are tied true and `alert_tx_o` is left unconnected at the [instantiation][instantiation]. Entropy reaches software over TileLink only |
| Review        | TESTPLAN_REVIEWED                  | Done   | The [OpenTitan entropy source checklist][ot checklist] records the testplan review as complete upstream. The V1 testpoints of the [Entropy source testplan][], `smoke` plus the imported CSR testpoints, apply as written. The testbench still drives the CSRNG hardware and external health test interfaces that Mocha ties off; those testpoints remain valid at block level |
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done   | Error scenarios, maximum RNG rate and stress tests are covered in the [Entropy source testplan][]; security countermeasures are captured in the sec_cm testplan, but V2S is not used in Mocha; power and debug are N/A |
| Simulation    | SIM_TB_ENV_CREATED                 | Done   | CIP-based UVM environment with TL, RNG, CSRNG and external health test agents and scoreboard |
| Tests         | SIM_SMOKE_TEST_PASSING             | Done   | All V1 testpoints (`entropy_src_smoke` and the five CSR tests): 30/30 passed, 5 seeds each, with Xcelium on November 18, 2026 at commit `4c320ef` with the [reset guard fix][reset fix] applied; `entropy_src_csr_mem_rw_with_rand_reset` also passed 20/20 on its own |
| Regression    | SIM_SMOKE_REGRESSION_SETUP         | Done   | `smoke` regression in `entropy_src_base_sim_cfg.hjson` selects `entropy_src_smoke`; the aggregate Mocha config imports the 16-bit RNG simulation config, matching the Mocha noise source width |
| Regression    | SIM_NIGHTLY_REGRESSION_SETUP       | Done   | The Entropy source is included in `mocha_sim_cfgs.hjson`; results are published on the [COSMIC reports dashboard][] |
| Coverage      | SIM_COVERAGE_MODEL_ADDED           | Done   | Block-level coverage is in `entropy_src_cov_if.sv`, bound into the DUT by `entropy_src_cov_bind.sv` |
| Tests         | FPV_MAIN_ASSERTIONS_PROVEN         | N/A    | This V1 sign-off uses simulation; TLUL and CSR assertions are enabled in the simulation testbench |
| Regression    | FPV_REGRESSION_SETUP               | N/A    | No Entropy source FPV regression is configured in Mocha |

### V2

*Checklist to be defined - see [stages.md][verification stages].*

### V3

*Checklist to be defined - see [stages.md][verification stages].*

[block doc]: ../../hw/vendor/lowrisc_ip/ip/entropy_src/README.md
[stages]: stages.md
[missing asserts]: https://github.com/lowRISC/mocha/issues/713
[design stages]: stages.md#hardware-ip-block-design-stages
[verification stages]: stages.md#hardware-ip-block-verification-stages
[OpenTitan hash]: https://github.com/lowRISC/opentitan/tree/bf4a2b24e41742151cfce9c4041e959a3ba76ca3
[OpenTitan D1 sign-off]: https://github.com/lowRISC/opentitan/pull/4413
[D1 checklist]: stages.md#d1-design-sign-off-checklist
[d1-commit]: https://github.com/lowRISC/mocha/commit/11ca7dd6438a11c2b3fe1d20c2cd0ce4a1e37f0a
[registers]: ../../hw/vendor/lowrisc_ip/ip/entropy_src/doc/registers.md
[top_pkg]: ../../hw/top_chip/rtl/top_pkg.sv
[output asserts]: https://github.com/lowRISC/mocha/blob/11ca7dd6438a11c2b3fe1d20c2cd0ce4a1e37f0a/hw/vendor/lowrisc_ip/ip/entropy_src/rtl/entropy_src.sv#L282-L325
[ot checklist]: ../../hw/vendor/lowrisc_ip/ip/entropy_src/doc/checklist.md
[lint waivers]: ../../hw/top_chip/lint/top_chip_system.vlt
[patch]: ../../hw/vendor/patches/lowrisc_ip/entropy_src
[V1 checklist]: stages.md#v1-verification-sign-off-checklist
[v1-commit]: https://github.com/lowRISC/mocha/commit/4c320ef82c8e3f46acc69f069dc7c22f9c34d301
[theory]: ../../hw/vendor/lowrisc_ip/ip/entropy_src/doc/theory_of_operation.md
[instantiation]: https://github.com/lowRISC/mocha/blob/4c320ef82c8e3f46acc69f069dc7c22f9c34d301/hw/top_chip/rtl/top_chip_system.sv#L1019-L1066
[Entropy source DV document]: ../../hw/vendor/lowrisc_ip/ip/entropy_src/dv/README.md
[Entropy source testplan]: ../../hw/vendor/lowrisc_ip/ip/entropy_src/data/entropy_src_testplan.hjson
[tb.sv]: ../../hw/vendor/lowrisc_ip/ip/entropy_src/dv/tb/tb.sv
[entropy_src_bind.sv]: ../../hw/vendor/lowrisc_ip/ip/entropy_src/dv/sva/entropy_src_bind.sv
[reset fix]: ../../hw/vendor/patches/lowrisc_ip/entropy_src/0004_Fix_Rand_Reset_Guards.patch
[COSMIC reports dashboard]: https://dashboard.reports.lowrisc.org/cosmic/mocha/dashboard.html
