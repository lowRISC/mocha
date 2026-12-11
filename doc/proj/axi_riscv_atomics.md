# AXI RISC-V atomics

The AXI RISC-V atomics adapter is vendored from [PULP][block doc], with two CHERI changes that carry 16-byte capabilities in exclusive accesses and in AtomicSwap.
It sits on the DRAM path of [top_chip_system.sv][instantiation], between the DRAM port of the main crossbar and the tag controller.
It turns the exclusive accesses (LR/SC) and atomic transactions (AMOs) of the CPU into plain AXI accesses, so the DRAM behind it needs no support for either.
Its block-level testbench is described in the [DV document][dv doc].

The rest of this document contains the checklists for the AXI RISC-V atomics hardware IP block for the CHERI Mocha top.
For more details on the stages and the current state for each block, please refer to the [stages documentation][stages].

## Design sign-offs

### D1

*Not yet started - see [stages.md][design stages].*

### D2

*Checklist to be defined - see [stages.md][design stages].*

### D3

*Checklist to be defined - see [stages.md][design stages].*

## Verification sign-offs

### V1

All checklist items refer to the [V1 verification sign-off checklist][V1 checklist].
This sign-off is based on commit [`10839cadc4`][v1-commit].

| Type          | Item                               | Status      | Note/Collaterals |
|---------------|------------------------------------|-------------|------------------|
| Documentation | DV_DOC_DRAFT_COMPLETED             | Done        | [DV document][dv doc] |
| Documentation | TESTPLAN_COMPLETED                 | Done        | [Testplan][testplan], with the coverage plan |
| Testbench     | TB_TOP_CREATED                     | Done        | [`tb.sv`][tb] instantiates `axi_riscv_atomics_wrap` with the parameters of `top_chip_system.sv`, an AXI manager agent on its subordinate port and an AXI subordinate agent on its manager port |
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Done        | The AXI protocol assertions are bound to both ports, as manager and as subordinate, and check that the outputs of the DUT are known |
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | N/A         | The adapter instantiates no block with a sign-off of its own |
| Review        | DESIGN_SPEC_REVIEWED               | Not Started | |
| Review        | TESTPLAN_REVIEWED                  | Not Started | |
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done        | Error scenarios and stress have V2 testpoints in the [testplan][]; power, performance and debug are N/A |
| Simulation    | SIM_TB_ENV_CREATED                 | Done        | Both agents, the predictor and the scoreboard, which takes the monitors of both ports |
| Tests         | SIM_SMOKE_TEST_PASSING             | Done        | `axi_riscv_atomics_smoke` passes on Xcelium |
| Regression    | SIM_SMOKE_REGRESSION_SETUP         | Done        | `smoke` regression in [`axi_riscv_atomics_sim_cfg.hjson`][sim cfg] |
| Regression    | SIM_NIGHTLY_REGRESSION_SETUP       | Done        | The block is included in `mocha_sim_cfgs.hjson`; results are published on the [COSMIC reports dashboard][] |
| Coverage      | SIM_COVERAGE_MODEL_ADDED           | Done        | `axi_riscv_atomics_env_cov` samples `access_cg`; the other covergroups of the coverage plan come with the V2 tests |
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
[stages]: stages.md
[design stages]: stages.md#hardware-ip-block-design-stages
[verification stages]: stages.md#hardware-ip-block-verification-stages
[V1 checklist]: stages.md#v1-verification-sign-off-checklist
[v1-commit]: https://github.com/lowRISC/mocha/commit/10839cadc439925f010892ea5f4f5ee93f4667aa
[COSMIC reports dashboard]: https://dashboard.reports.lowrisc.org/cosmic/mocha/dashboard.html
