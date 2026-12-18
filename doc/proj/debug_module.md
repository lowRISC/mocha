# Debug Module

The Debug Module in Mocha is imported from the [PULP debug module][pulp-debug-repo].
The documentation for the hardware IP block is located [in the vendored HW directory tree][block doc].

## Design sign-offs

### D1

The Debug Module used for D1 sign-off is revision [358f9011][debug-hash], the same as used in OpenTitan.
The sign-off checklist items are described in the [D1 design sign-off checklist][D1 checklist].

This D1 signoff is for the non-CHERI version of the debug module currently instantiated in Mocha.
The only planned changes to the debug module after D1 are modest changes in the debug ROM and debug memory to enable capability-aware debugging.

| Type          | Item                       | Status | Note/Collaterals |
|---------------|----------------------------|--------|------------------|
| Documentation | SPEC_COMPLETED             | Done   | [Debug Module specification][block doc].
| Documentation | CSR_DEFINED                | Done   | The DMI registers are defined here: [DMI registers][dmi-registers]. The memory-mapped registers from the core are defined here: [Debug Memory Map][bus-registers].
| RTL           | CLKRST_CONNECTED           | Done   | `dm_top` correctly connects `clk_i` and `rst_ni` to `dm_csrs`, `dm_sba`, and `dm_mem`. `dm_csrs` instantiates a `prim_fifo_sync` that connects up the right clock, but changes reset domain to `dmi_rst_ni`, with a comment confirming this is intended. `dm_mem` correctly connects `clk_i` and `rst_ni` to the `debug_rom`. `dm_sba` and `debug_rom` have no further submodules.
| RTL           | IP_TOP                     | Done   | This module is defined in `dm_top.sv`.
| RTL           | IP_INSTANTIABLE            | Done   | It is instantiated in top chip system.
| RTL           | PHYSICAL_MACROS_DEFINED_80 | Done   | The debug module includes a script-generated [Debug ROM][debug-rom]. This is currently 160 bytes.
| RTL           | FUNC_IMPLEMENTED           | Done   | Debug functionality is already implemented and smoke tested within Mocha. Small changes are expected to support capability debugging.
| RTL           | ASSERT_KNOWN_ADDED         | Done   | These are patched into the vendored `dm_top.sv`
| Code Quality  | LINT_SETUP                 | Done   | Verilator linting is performed as part of the Mocha build. Waivers are specified in [pulp_riscv_dbg.vlt][debug-waivers].

## Verification sign-offs

### V1

All checklist items refer to the [V1 verification sign-off checklist][V1 checklist].
This sign-off is based on commit [`6a50ac3`][v1-commit].

| Type          | Item                               | Status | Note/Collaterals |
|---------------|------------------------------------|--------|------------------|
| Documentation | DV_DOC_DRAFT_COMPLETED             | Done   | [DV document][dv doc] |
| Documentation | TESTPLAN_COMPLETED                 | Done   | [Testplan][testplan] defines the V1 smoke test and the V2 testpoints. The functional coverage plan is in the [Coverage section][dv coverage] of the DV document |
| Testbench     | TB_TOP_CREATED                     | Done   | [`tb.sv`][tb] instantiates `riscv_debug_module` with the parameters of `u_riscv_debug_module` in `top_chip_system.sv`, `clk_rst_if` for the clock and reset, the JTAG interface of a JTAG agent on its JTAG port, the AXI interfaces of a subordinate agent on its host port and of a manager agent on its device port, and a pin interface for `debug_en_i`, `ndmreset_ack_i`, `testmode_i`, `test_rst_ni` and the three request and enable outputs |
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Done   | [`axi_mgr_protocol_bind.sv`][mgr bind] and [`axi_sub_protocol_bind.sv`][sub bind] bind the AXI protocol assertions to both AXI ports, as manager and as subordinate. `tb.sv` checks that the sideband fields of the host port requests and of the device port responses are known, and that TDO is driven and known while the TAP shifts. The wrapper carries the assertions of the disabled module and the vendored `dm_top` its known-output assertions. `tb.sv` turns off one assertion of the device port adapter, `DataKnown_A`, which checks the write data of a read ([#978][] item 3) |
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | Waived | `dm_top` and `dmi_jtag` are the debug module itself and are verified by this testbench. The OpenTitan primitives of the block are unmodified in Mocha: the four `prim_blanker` instances of the wrapper, `prim_fifo_sync` in `dm_csrs`, `prim_clock_inv` in `dmi_jtag_tap`, and `prim_flop_2sync`, `prim_clock_mux2` and the two `prim_fifo_async_simple` in `dmi_cdc`. `prim_fifo_sync` is verified standalone upstream through FPV, the others through the OpenTitan IPs that instantiate them and through this testbench, as every DMI access crosses `dmi_cdc`. The host port adapter `axi_adapter` from CVA6 and `axi_to_mem` from the PULP `axi` repository have no sign-off of their own, are covered through the block tests and are waived for now |
| Review        | DESIGN_SPEC_REVIEWED               | Done   | The RISC-V Debug Specification 0.13.2 and the [PULP documentation][block doc] were reviewed against the Mocha wrapper while the [DV document][dv doc] and the [testplan][] ([#981][]) and the testbench ([#982][]) were written. The disagreements and gaps found are open in [#978][], [#979][] and [#980][] |
| Review        | TESTPLAN_REVIEWED                  | Done   | The [testplan][] was reviewed and approved in [#981][], and its changes in [#982][] |
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done   | Error scenarios, stress and the debug enable have V2 testpoints in the [testplan][]. The module is the debug feature of the chip and has no interrupt, power management or performance requirement |
| Simulation    | SIM_TB_ENV_CREATED                 | Done   | The JTAG agent with its DMI and system bus monitors, the two AXI agents and the pins monitor feed the predictor. The scoreboard checks the AXI ports and the pins against its predictions |
| Tests         | SIM_SMOKE_TEST_PASSING             | Done   | `riscv_debug_module_smoke`: 5/5 passed, 5 seeds, with Xcelium on December 18, 2026 at commit `6a50ac3` |
| Regression    | SIM_SMOKE_REGRESSION_SETUP         | Done   | `smoke` regression in [`riscv_debug_module_sim_cfg.hjson`][sim cfg] |
| Regression    | SIM_NIGHTLY_REGRESSION_SETUP       | Done   | The block is included in `mocha_sim_cfgs.hjson` |
| Coverage      | SIM_COVERAGE_MODEL_ADDED           | Done   | Block-level coverage is in [`riscv_debug_module_env_cov.svh`][cov model], which samples `sba_access_cg` on each system bus access and `dmi_access_cg` on each DMI access |
| Tests         | FPV_MAIN_ASSERTIONS_PROVEN         | N/A    | This V1 sign-off uses simulation |
| Regression    | FPV_REGRESSION_SETUP               | N/A    | This V1 sign-off uses simulation. `riscv_debug_module_fpv` in `top_chip_fpv_ip_cfgs.hjson` proves the outputs of the disabled module |

### V2

*Checklist to be defined - see [stages.md][verification stages].*

### V3

*Checklist to be defined - see [stages.md][verification stages].*

[block doc]: ../../hw/vendor/pulp_riscv_dbg/doc/debug-system.md
[pulp-debug-repo]: https://github.com/pulp-platform/riscv-dbg
[debug-hash]: https://github.com/pulp-platform/riscv-dbg/tree/358f9011
[dmi-registers]: ../../hw/vendor/pulp_riscv_dbg/doc/debug-system.md#debug-module-registers
[bus-registers]: ../../hw/vendor/pulp_riscv_dbg/doc/debug-system.md#debug-memory-map
[D1 checklist]: stages.md#d1-design-sign-off-checklist
[debug-rom]: ../../hw/vendor/pulp_riscv_dbg/debug_rom/debug_rom.sv
[debug-waivers]: ../../hw/vendor/lint/pulp_riscv_dbg.vlt
[verification stages]: stages.md#hardware-ip-block-verification-stages
[V1 checklist]: stages.md#v1-verification-sign-off-checklist
[v1-commit]: https://github.com/lowRISC/mocha/commit/6a50ac3f672921546f5e6c7efdc11891c05b1ea5
[dv doc]: ../../hw/ip/riscv_debug_module/dv/README.md
[testplan]: ../../hw/ip/riscv_debug_module/data/riscv_debug_module_testplan.hjson
[tb]: ../../hw/ip/riscv_debug_module/dv/tb/tb.sv
[sim cfg]: ../../hw/ip/riscv_debug_module/dv/riscv_debug_module_sim_cfg.hjson
[COSMIC reports dashboard]: https://dashboard.reports.lowrisc.org/cosmic/mocha/dashboard.html
[#978]: https://github.com/lowRISC/mocha/issues/978
[#981]: https://github.com/lowRISC/mocha/pull/981
[#979]: https://github.com/lowRISC/mocha/issues/979
[#980]: https://github.com/lowRISC/mocha/issues/980
[cov model]: ../../hw/ip/riscv_debug_module/dv/env/riscv_debug_module_env_cov.svh
[#982]: https://github.com/lowRISC/mocha/pull/982
[dv coverage]: ../../hw/ip/riscv_debug_module/dv/README.md#coverage
[mgr bind]: ../../hw/ip/dv/axi_agent/sva/axi_mgr_protocol_bind.sv
[sub bind]: ../../hw/ip/dv/axi_agent/sva/axi_sub_protocol_bind.sv
