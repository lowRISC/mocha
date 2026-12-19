# UART

The UART in Mocha is the UART 16550, vendored from [lowRISC/uart-16550][upstream] at [`90945e7`][vendored rev], with two Mocha patches to its testbench, for the DVSim settings and for the alert and register APIs.
It wraps the OpenTitan UART core behind the register translator `uart16550_translate`, which maps the 16550 register map onto the registers of the core.
The [UART 16550 documentation][uart16550 doc] lists the 16550 features it supports, and the documentation of the OpenTitan UART core is located [in the vendored HW directory tree][block doc].
It is instantiated as `u_uart` in [top_chip_system.sv][instantiation].
Its block-level testbench is described in the [DV document][dv doc].

The rest of this document contains the design and verification checklists for the UART hardware IP block for the CHERI Mocha top.
For more details on the stages and the current state for each block, please refer to the [stages documentation][stages].
To facilitate the sign-off process, we can take inspiration from the [design and verification sign-offs][UART sign-off] done for UART in OpenTitan.

## Design sign-offs

### D1

The UART used for D1 sign-off is the one imported from OpenTitan at revision [d96fc2a][OpenTitan hash].
The register translator `uart16550_translate` is not covered by this D1 sign-off and will be captured as part of D2.
The sign-off checklist items are described in the [D1 design sign-off checklist][D1 checklist].
This sign-off is based on commit [`a413a52`][d1-commit].

| Type          | Item                       | Status | Note/Collaterals |
|---------------|----------------------------|--------|------------------|
| Documentation | SPEC_COMPLETED             | Done   | [UART specification][block doc].
| Documentation | CSR_DEFINED                | Done   | [UART registers][registers].
| RTL           | CLKRST_CONNECTED           | Done   | Modules containing submodules checked: uart.sv, uart_core.sv and uart_reg_top.sv. Modules without clocks and resets are confirmed to be purely combinational: tlul_rsp_intg_gen, prim_subreg_ext and prim_onehot_enc.
| RTL           | IP_TOP                     | Done   | This modules is defined in uart.sv
| RTL           | IP_INSTANTIABLE            | Done   | It is instantiated in top chip system.
| RTL           | PHYSICAL_MACROS_DEFINED_80 | Done   | UART receive and transmit FIFO depths defined in uart_reg_pkg.
| RTL           | FUNC_IMPLEMENTED           | Done   | All functionality already implemented.
| RTL           | ASSERT_KNOWN_ADDED         | Done   | Output assertions are [here][output asserts].
| Code Quality  | LINT_SETUP                 | Done   | This is part of the top Verilator setup. [Two lint warnings are waived][lint waivers] as they are stylistic.

### D2

*Checklist to be defined - see [stages.md][design stages].*

### D3

*Checklist to be defined - see [stages.md][design stages].*

## Verification sign-offs

### V1

All checklist items refer to the [V1 verification sign-off checklist][V1 checklist].
This sign-off of the UART 16550 is based on commit [`01e6d8e`][V1 commit].

| Type          | Item                               | Status | Note/Collaterals |
|---------------|------------------------------------|--------|------------------|
| Documentation | DV_DOC_DRAFT_COMPLETED             | Done   | [DV document][dv doc] |
| Documentation | TESTPLAN_COMPLETED                 | Done   | [Testplan][testplan] defines the smoke and CSR testpoints at V1 and the V2 testpoints. The functional coverage plan is in the [Coverage section][dv coverage] of the DV document |
| Testbench     | TB_TOP_CREATED                     | Done   | [`tb.sv`][tb] instantiates `uart16550` with the parameters of `u_uart` in `top_chip_system.sv`, `clk_rst_if` for the clock and reset, the TL-UL interface of a host agent on its register port, the UART interface of a UART agent on its serial pins and the alert interface of an alert agent on its `fatal_fault` alert. The interrupt outputs are connected to `tb.sv` signals |
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Done   | [`uart16550_bind.sv`][bind] binds the TL-UL protocol assertions to the register port. `tb.sv` checks that the serial output is known and that three interrupts stay low, two of them disabled by the wrapper. The OpenTitan core carries its known-output assertions |
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | Done   | The OpenTitan UART core is vendored from OpenTitan, where its version 2.1.0 is at V2S ([`uart.hjson`][ot uart hjson]), with no functional RTL patch in Mocha. Its block-level testbench runs in the Mocha nightly regression. The TL-UL integrity generators and `prim_sparse_fsm_flop` of the register translator come unmodified from the vendored OpenTitan IP and are verified through the OpenTitan IPs that instantiate them |
| Review        | DESIGN_SPEC_REVIEWED               | Done   | The [UART 16550 documentation][uart16550 doc] was reviewed and approved in [lowRISC/uart-16550#7][uart-16550 #7], and reviewed against the 16550 specification when the [testplan][] was written in [lowRISC/uart-16550#18][uart-16550 #18] |
| Review        | TESTPLAN_REVIEWED                  | Done   | The [testplan][] was reviewed and approved in [lowRISC/uart-16550#18][uart-16550 #18] and [lowRISC/uart-16550#23][uart-16550 testplan] |
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done   | Bus errors, receive errors, alerts, interrupts, FIFO levels, line configuration and stress with random reset have V2 testpoints in the [testplan][]. Power, performance and debug are N/A |
| Simulation    | SIM_TB_ENV_CREATED                 | Done   | The environment has the TL-UL, UART and alert agents, the predictor, which takes the TL-UL monitor, and the scoreboard, which takes the predictions and the UART monitor. It checks the alert monitor events |
| Tests         | SIM_SMOKE_TEST_PASSING             | Done   | `uart16550_smoke`: 10/10 passed, 10 seeds, with Xcelium on December 18, 2026 at commit [`01e6d8e`][V1 commit] |
| Regression    | SIM_SMOKE_REGRESSION_SETUP         | Done   | `smoke` regression in [`uart16550_sim_cfg.hjson`][sim cfg] |
| Regression    | SIM_NIGHTLY_REGRESSION_SETUP       | Done   | The block is included in `mocha_sim_cfgs.hjson`, and its results are published on the [COSMIC reports dashboard][]. Its `nightly` regression runs ten smoke seeds and the five CSR tests |
| Coverage      | SIM_COVERAGE_MODEL_ADDED           | Done   | Block-level coverage is in [`uart16550_env_cov.sv`][cov model], which samples `reg_access_cg` on each register access that completes without an error and `char_cg` on each character transmitted and received |
| Tests         | FPV_MAIN_ASSERTIONS_PROVEN         | N/A    | This V1 sign-off uses simulation |
| Regression    | FPV_REGRESSION_SETUP               | N/A    | This V1 sign-off uses simulation |

### V2

*Checklist to be defined - see [stages.md][verification stages].*

### V3

*Checklist to be defined - see [stages.md][verification stages].*

[block doc]: ../../hw/vendor/lowrisc_ip/ip/uart/README.md
[stages]: stages.md
[UART sign-off]: https://github.com/lowRISC/opentitan/pull/615
[OpenTitan hash]: https://github.com/lowRISC/opentitan/tree/d96fc2abd7b3c547f8a31ac4cb5a0bac645a7d1f
[D1 checklist]: stages.md#d1-design-sign-off-checklist
[registers]: ../../hw/vendor/lowrisc_ip/ip/uart/doc/registers.md
[output asserts]: https://github.com/lowRISC/mocha/blob/a413a5274bfbdc119dabf16c5ba27d3580b68903/hw/vendor/lowrisc_ip/ip/uart/rtl/uart.sv#L122-L140
[lint waivers]: https://github.com/lowRISC/mocha/blob/a413a5274bfbdc119dabf16c5ba27d3580b68903/hw/top_chip/lint/top_chip_system.vlt#L98-L100
[design stages]: stages.md#hardware-ip-block-design-stages
[V1 checklist]: stages.md#v1-verification-sign-off-checklist
[verification stages]: stages.md#hardware-ip-block-verification-stages
[V1 commit]: https://github.com/lowRISC/mocha/commit/01e6d8e7c20fd60b32e35984f3b0f417aae2f3a7
[d1-commit]: https://github.com/lowRISC/mocha/commit/a413a5274bfbdc119dabf16c5ba27d3580b68903
[ot uart hjson]: ../../hw/vendor/lowrisc_ip/ip/uart/data/uart.hjson
[COSMIC reports dashboard]: https://dashboard.reports.lowrisc.org/cosmic/mocha/dashboard.html
[upstream]: https://github.com/lowRISC/uart-16550
[vendored rev]: https://github.com/lowRISC/uart-16550/tree/90945e7ce53e4116c7d9816ffd1604df43f4bcfd
[uart16550 doc]: ../../hw/vendor/uart_16550/hw/ip/uart16550/README.md
[instantiation]: ../../hw/top_chip/rtl/top_chip_system.sv
[dv doc]: ../../hw/vendor/uart_16550/hw/ip/uart16550/doc/dv/README.md
[dv coverage]: ../../hw/vendor/uart_16550/hw/ip/uart16550/doc/dv/README.md#coverage
[testplan]: ../../hw/vendor/uart_16550/hw/ip/uart16550/data/uart16550_testplan.hjson
[tb]: ../../hw/vendor/uart_16550/hw/ip/uart16550/dv/tb/tb.sv
[bind]: ../../hw/vendor/uart_16550/hw/ip/uart16550/dv/tb/uart16550_bind.sv
[sim cfg]: ../../hw/vendor/uart_16550/hw/ip/uart16550/dv/uart16550_sim_cfg.hjson
[cov model]: ../../hw/vendor/uart_16550/hw/ip/uart16550/dv/env/uart16550_env_cov.sv
[uart-16550 #7]: https://github.com/lowRISC/uart-16550/pull/7
[uart-16550 #18]: https://github.com/lowRISC/uart-16550/pull/18
[uart-16550 testplan]: https://github.com/lowRISC/uart-16550/pull/23
