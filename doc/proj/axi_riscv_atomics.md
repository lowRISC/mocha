# AXI RISC-V atomics

The AXI RISC-V atomics adapter is vendored from [PULP][block doc], with two CHERI changes that carry 16-byte capabilities in exclusive accesses and in AtomicSwap.
It sits on the DRAM path of [top_chip_system.sv][instantiation], between the DRAM port of the main crossbar and the tag controller.
It turns the exclusive accesses (LR/SC) and atomic transactions (AMOs) of the CPU into plain AXI accesses, so the DRAM behind it needs no support for either.
Its block-level testbench is described in the [DV document][dv doc].

The rest of this document contains the checklists for the AXI RISC-V atomics hardware IP block for the CHERI Mocha top.
For more details on the stages and the current state for each block, please refer to the [stages documentation][stages].

## Design sign-offs

### D1

*Not yet started, tracked in [#969][] - see [stages.md][design stages].*

### D2

*Checklist to be defined - see [stages.md][design stages].*

### D3

*Checklist to be defined - see [stages.md][design stages].*

## Verification sign-offs

### V1

All checklist items refer to the [V1 verification sign-off checklist][V1 checklist].
This sign-off is based on commit [`da783f2`][v1-commit] (nightly 2026-12-18).

| Type          | Item                               | Status      | Note/Collaterals |
|---------------|------------------------------------|-------------|------------------|
| Documentation | DV_DOC_DRAFT_COMPLETED             | Done        | [DV document][dv doc] |
| Documentation | TESTPLAN_COMPLETED                 | Done        | [Testplan][testplan] defines the V1 smoke test and the V2 testpoints. The functional coverage plan is in the [Coverage section][dv coverage] of the DV document |
| Testbench     | TB_TOP_CREATED                     | Done        | [`tb.sv`][tb] instantiates `axi_riscv_atomics_wrap` with the parameters of `top_chip_system.sv`, `clk_rst_if` for the clock and reset, and the AXI interfaces of a manager agent on its subordinate port and of a subordinate agent on its manager port |
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Done        | [`axi_mgr_protocol_bind.sv`][mgr bind] and [`axi_sub_protocol_bind.sv`][sub bind] bind the AXI protocol assertions to both ports, as manager and as subordinate. They check that the handshake, control and data fields of the DUT outputs are known |
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | Waived      | `axi_riscv_amos`, `axi_riscv_amos_alu`, `axi_riscv_lrsc` and `axi_res_tbl` of the vendored PULP adapter and `stream_arbiter` of `hw/ip/common_cells`, with the cells below it, have no sign-off of their own. They are verified through the adapter tests and waived for now |
| Review        | DESIGN_SPEC_REVIEWED               | Done        | The [PULP documentation][block doc] and the two CHERI changes were reviewed against the Mocha instance when the [DV document][dv doc] and the [testplan][] were written in [#930][]. The disagreement found with the RTL is open in [#939][] |
| Review        | TESTPLAN_REVIEWED                  | Done        | The [testplan][] was reviewed and approved in [#930][] |
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done        | Error scenarios and stress have V2 testpoints in the [testplan][]; power, performance and debug are N/A |
| Simulation    | SIM_TB_ENV_CREATED                 | Done        | Both agents, the predictor and the scoreboard, which takes the monitors of both ports |
| Tests         | SIM_SMOKE_TEST_PASSING             | Done        | `axi_riscv_atomics_smoke`: 5/5 passed, 5 seeds, with Xcelium in the nightly of 2026-12-18 at commit `da783f2` |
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
[dv doc]: ../../hw/ip/axi_riscv_atomics/dv/README.md
[testplan]: ../../hw/ip/axi_riscv_atomics/data/axi_riscv_atomics_testplan.hjson
[tb]: ../../hw/ip/axi_riscv_atomics/dv/tb/tb.sv
[sim cfg]: ../../hw/ip/axi_riscv_atomics/dv/axi_riscv_atomics_sim_cfg.hjson
[cov model]: ../../hw/ip/axi_riscv_atomics/dv/env/axi_riscv_atomics_env_cov.svh
[stages]: stages.md
[design stages]: stages.md#hardware-ip-block-design-stages
[verification stages]: stages.md#hardware-ip-block-verification-stages
[V1 checklist]: stages.md#v1-verification-sign-off-checklist
[v1-commit]: https://github.com/lowRISC/mocha/commit/da783f2fc8348c91705a02415d0765fd3839f626
[COSMIC reports dashboard]: https://dashboard.reports.lowrisc.org/cosmic/mocha/dashboard.html
[#930]: https://github.com/lowRISC/mocha/pull/930
[#939]: https://github.com/lowRISC/mocha/issues/939
[#969]: https://github.com/lowRISC/mocha/issues/969
[dv coverage]: ../../hw/ip/axi_riscv_atomics/dv/README.md#coverage
[mgr bind]: ../../hw/ip/dv/axi_agent/sva/axi_mgr_protocol_bind.sv
[sub bind]: ../../hw/ip/dv/axi_agent/sva/axi_sub_protocol_bind.sv
