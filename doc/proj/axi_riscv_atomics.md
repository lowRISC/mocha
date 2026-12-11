# AXI RISC-V atomics

The AXI RISC-V atomics adapter is vendored from [PULP][block doc], with two CHERI changes that carry 16-byte capabilities in exclusive accesses and in AtomicSwap.
It sits on the DRAM path of [top_chip_system.sv][instantiation], between the DRAM port of the main crossbar and the tag controller.
It turns the exclusive accesses (LR/SC) and atomic transactions (AMOs) of the CPU into plain AXI accesses, so the DRAM behind it needs no support for either.
Its block-level testbench is described in the [DV document][dv doc].

The rest of this document contains the checklists for the AXI RISC-V atomics hardware IP block for the CHERI Mocha top.
For more details on the stages and the current state for each block, please refer to the [stages documentation][stages].

## Design sign-offs

### D1

The sign-off checklist items are described in the [D1 design sign-off checklist][D1 checklist].
This sign-off is based on commit [`76e9332b`][d1-commit], plus the output known assertions added with this sign-off.

| Type          | Item                       | Status      | Note/Collaterals |
|---------------|----------------------------|-------------|------------------|
| Documentation | SPEC_COMPLETED             | Done        | [RISC-V atomics adapter specification][block doc], covering the supported vanilla atomics operations and RISC-V extension. Two changes add support for LR.Y, SC.Y and AMOSWAP.Y instructions from the RISC-V CHERI specification (RVY).
| Documentation | CSR_DEFINED                | Done        | This adapter has no CSRs; it is configured entirely by parameters.
| RTL           | CLKRST_CONNECTED           | Done        | Modules containing submodules checked: `axi_riscv_atomics_wrap`, `axi_riscv_atomics`, `axi_riscv_amos`, `axi_riscv_lrsc`, `axi_res_tbl`, `stream_arbiter`, `stream_arbiter_flushable` and `rr_arb_tree`. Modules without clocks and resets are confirmed to be purely combinational: `axi_riscv_amos_alu` and `lzc`.
| RTL           | IP_TOP                     | Done        | This module is defined in [`axi_riscv_atomics_wrap.sv`][rtl] which is provided by the fusesoc core `cosmic:pulp:axi_riscv_atomics`.
| RTL           | IP_INSTANTIABLE            | Done        | This module is instantiated in [`top_chip_system.sv`][instantiation]. This top compiles and elaborates in Verilator.
| RTL           | PHYSICAL_MACROS_DEFINED_80 | Done        | This module has no memory macros or analogue components. There is no FIFO in this module.
| RTL           | FUNC_IMPLEMENTED           | Done        | All functionality already implemented. All DRAM accesses pass through this module.
| RTL           | ASSERT_KNOWN_ADDED         | Done        | Output assertions are [in `axi_riscv_atomics_wrap.sv`][output asserts], added with this sign-off. Subordinate `r_data` and manager `w_data` are not checked to allow uninitialised reads.
| Code Quality  | LINT_SETUP                 | Done        | Verilator lint target with `-Wall` in `top_chip_system.core` passes. [7 lint waivers][lint waivers] were added for the RISC-V atomics adapter.

### D2

*Checklist to be defined - see [stages.md][design stages].*

### D3

*Checklist to be defined - see [stages.md][design stages].*

## Verification sign-offs

### V1

All checklist items refer to the [V1 verification sign-off checklist][V1 checklist].
This sign-off is based on commit [`17f9f8f`][v1-commit] (nightly 2026-12-21).

| Type          | Item                               | Status      | Note/Collaterals |
|---------------|------------------------------------|-------------|------------------|
| Documentation | DV_DOC_DRAFT_COMPLETED             | Done        | [DV document][dv doc] |
| Documentation | TESTPLAN_COMPLETED                 | Done        | [Testplan][testplan] defines the V1 smoke test and the V2 testpoints. The functional coverage plan is in the [Coverage section][dv coverage] of the DV document |
| Testbench     | TB_TOP_CREATED                     | Done        | [`tb.sv`][tb] instantiates `axi_riscv_atomics_wrap` with the parameters of `top_chip_system.sv`, `clk_rst_if` for the clock and reset, and the AXI interfaces of a manager agent on its subordinate port and of a subordinate agent on its manager port |
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Done        | [`axi_mgr_protocol_bind.sv`][mgr bind] and [`axi_sub_protocol_bind.sv`][sub bind] bind the AXI protocol assertions to both ports, as manager and as subordinate. They check that the handshake, control and data fields of the DUT outputs are known |
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | Waived      | `stream_arbiter` of `hw/ip/common_cells`, with the cells below it, has no sign-off of its own. It is verified through the adapter tests and waived for now |
| Review        | DESIGN_SPEC_REVIEWED               | Done        | The [PULP documentation][block doc] and the two CHERI changes were reviewed against the Mocha instance when the [DV document][dv doc] and the [testplan][] were written in [#930][]. The disagreement found with the RTL is open in [#939][] |
| Review        | TESTPLAN_REVIEWED                  | Done        | The [testplan][] was reviewed and approved in [#930][] |
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done        | Error scenarios, stress and the latency of AMOs have V2 testpoints in the [testplan][]. Power and debug are N/A |
| Simulation    | SIM_TB_ENV_CREATED                 | Done        | Both agents, the predictor and the scoreboard, which takes the monitors of both ports |
| Tests         | SIM_SMOKE_TEST_PASSING             | Done        | `axi_riscv_atomics_smoke`: 5/5 passed, 5 seeds, with Xcelium in the nightly of 2026-12-21 at commit `17f9f8f` |
| Regression    | SIM_SMOKE_REGRESSION_SETUP         | Done        | `smoke` regression in [`axi_riscv_atomics_sim_cfg.hjson`][sim cfg] |
| Regression    | SIM_NIGHTLY_REGRESSION_SETUP       | Done        | The block is included in `mocha_sim_cfgs.hjson`; results are published on the [COSMIC reports dashboard][] |
| Coverage      | SIM_COVERAGE_MODEL_ADDED           | Done        | Block-level coverage is in [`axi_riscv_atomics_env_cov.svh`][cov model], which samples `access_cg` |
| Tests         | FPV_MAIN_ASSERTIONS_PROVEN         | N/A         | Simulation only |
| Regression    | FPV_REGRESSION_SETUP               | N/A         | Simulation only |

### V2

*Checklist to be defined - see [stages.md][verification stages].*

### V3

*Checklist to be defined - see [stages.md][verification stages].*

[block doc]: ../../hw/vendor/axi_riscv_atomics/README.md
[instantiation]: ../../hw/top_chip/rtl/top_chip_system.sv
[stages]: stages.md
[design stages]: stages.md#hardware-ip-block-design-stages
[D1 checklist]: stages.md#d1-design-sign-off-checklist
[d1-commit]: https://github.com/lowRISC/mocha/commit/76e9332b18883409793eb67f09630f2fa7daa806
[rtl]: ../../hw/vendor/axi_riscv_atomics/src/axi_riscv_atomics_wrap.sv
[output asserts]: https://github.com/lowRISC/axi_riscv_atomics/blob/557178686518f108037e6bc4f52e87f152f69a94/src/axi_riscv_atomics_wrap.sv#L153-L197
[lint waivers]: https://github.com/lowRISC/mocha/blob/76e9332b18883409793eb67f09630f2fa7daa806/hw/top_chip/lint/top_chip_system.vlt#L217-L224
[verification stages]: stages.md#hardware-ip-block-verification-stages
[dv doc]: ../../hw/ip/axi_riscv_atomics/dv/README.md
[testplan]: ../../hw/ip/axi_riscv_atomics/data/axi_riscv_atomics_testplan.hjson
[tb]: ../../hw/ip/axi_riscv_atomics/dv/tb/tb.sv
[sim cfg]: ../../hw/ip/axi_riscv_atomics/dv/axi_riscv_atomics_sim_cfg.hjson
[cov model]: ../../hw/ip/axi_riscv_atomics/dv/env/axi_riscv_atomics_env_cov.svh
[V1 checklist]: stages.md#v1-verification-sign-off-checklist
[v1-commit]: https://github.com/lowRISC/mocha/commit/17f9f8f10dbfd50b0c164258b0272e93b2426e00
[COSMIC reports dashboard]: https://dashboard.reports.lowrisc.org/cosmic/mocha/dashboard.html
[#930]: https://github.com/lowRISC/mocha/pull/930
[#939]: https://github.com/lowRISC/mocha/issues/939
[dv coverage]: ../../hw/ip/axi_riscv_atomics/dv/README.md#coverage
[mgr bind]: ../../hw/ip/dv/axi_agent/sva/axi_mgr_protocol_bind.sv
[sub bind]: ../../hw/ip/dv/axi_agent/sva/axi_sub_protocol_bind.sv
