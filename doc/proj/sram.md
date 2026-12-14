# SRAM

The SRAM is specified in the [SRAM specification][block doc] and implemented in `axi_sram.sv`.
The block converts AXI4 requests from the main crossbar into accesses on two `prim_ram_1p` instances: a data RAM and a separate tag RAM holding one CHERI tag bit per 128-bit aligned region, communicated over `wuser` and `ruser`.
It is sized for Mocha in [top_chip_system.sv][instantiation]: 128 KiB of data, so a 14-bit word address.

The rest of this document contains the design checklist for the SRAM hardware IP block for the CHERI Mocha top.
For more details on the stages and the current state for each block, please refer to the [stages documentation][stages].

## Design sign-offs

### D1

The sign-off checklist items are described in the [D1 design sign-off checklist][D1 checklist].
This sign-off is based on commit [`e9a63ad`][d1-commit].

| Type          | Item                       | Status      | Note/Collaterals |
|---------------|----------------------------|-------------|------------------|
| Documentation | SPEC_COMPLETED             | Done        | [SRAM specification][block doc] in the architecture document.
| Documentation | CSR_DEFINED                | Done        | The block has no registers; it is addressed as memory over AXI4.
| RTL           | CLKRST_CONNECTED           | Done        | Modules containing submodules checked: `axi_sram.sv`, `axi_to_detailed_mem.sv`, which also declares `mem_stream_to_banks_detailed`, `stream_fork_dynamic.sv`, `fifo_v3.sv`, `prim_fifo_sync.sv`, `prim_fifo_sync_cnt.sv` and `prim_count.sv`. The remaining submodules are leaves: `stream_fork`, `prim_flop` and `prim_ram_1p` take a clock and reset, and `stream_join`, `stream_join_dynamic` and `stream_mux` are confirmed to be purely combinational.
| RTL           | IP_TOP                     | Done        | This module is defined in `axi_sram.sv`. It has its own [fusesoc core][fusesoc file] file and it is compiled as part of `top_chip_system.core`.
| RTL           | IP_INSTANTIABLE            | Done        | It is instantiated in top chip system.
| RTL           | PHYSICAL_MACROS_DEFINED_80 | Waived      | The data RAM is fixed at 16384 words of 64 bits and the tag RAM at 128 words of 64 bits, one tag bit per capability slot. Both instances tie `cfg_i` to zero and leave `cfg_rsp_o` open; [issue #715][ram cfg] will bring the RAM configuration out to the block boundary as inputs and outputs. The RAM primitive itself is the subject of [issue #694][ram prim].
| RTL           | FUNC_IMPLEMENTED           | Done        | Aligned reads, writes, bursts and tag storage are implemented. Atomic requests are currently treated as regular requests; the RTL will be updated to return an AXI subordinate error as per [issue #695][atomics].
| RTL           | ASSERT_KNOWN_ADDED         | Done        | Output assertions are [here][output asserts] and cover the AXI response handshakes, the B channel and the R channel control fields. The read data and the tag data do not have assertions; memory that has never been written reads back as undefined, so tracking which locations are initialised is a DV task rather than an RTL one.
| Code Quality  | LINT_SETUP                 | Done        | `axi_sram.core` and `top_chip_system.core` each have a Verilator `lint` target with `-Wall`; the block produces no warnings in its own RTL and none are waived in [top_chip_system.vlt][lint waivers].

### D2

*Checklist to be defined - see [stages.md][design stages].*

### D3

*Checklist to be defined - see [stages.md][design stages].*

## Verification sign-offs

### V1

All checklist items refer to the [V1 verification sign-off checklist][V1 checklist].
This sign-off is based on commit [`9e2be26`][v1-commit].

| Type          | Item                               | Status | Note/Collaterals |
|---------------|------------------------------------|--------|------------------|
| Documentation | DV_DOC_DRAFT_COMPLETED             | Done   | [AXI SRAM DV document][] describes the goals, testbench architecture, checking strategy, coverage and assertions |
| Documentation | TESTPLAN_COMPLETED                 | Done   | [AXI SRAM testplan][] defines the V1 reset, write and read, tag write and capability read testpoints and post-V1 reset, initial value, data path, burst, ID, atomic, back-pressure, ordering, tag set, tag clear, tag read, tag isolation, instruction fetch and random testpoints; the [AXI SRAM vPlan][] maps them to the assertions and the tag write and tag read covergroups |
| Testbench     | TB_TOP_CREATED                     | Done   | [tb.sv][] instantiates the clock and reset and an AXI manager interface on the device port along with the SRAM DUT, with the parameters of the Mocha instance |
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Done   | The AXI agent binds the manager and subordinate protocol assertions into the interface of the port; [axi_sram_bind.sv][] binds the SRAM assertions of the vPlan into the DUT, and the SRAM RTL checks that outputs are known after reset |
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | Waived | The PULP `axi_to_detailed_mem` bridge, which Mocha patches for the CHERI tag, is also instantiated by `axi_to_tlul` through `axi_to_mem` and will be covered by its sign-off. The OpenTitan primitives (`prim_ram_1p`, `prim_count`, `prim_sparse_fsm_flop` and `prim_fifo_sync`) are unmodified in Mocha; `prim_count` and `prim_fifo_sync` are verified standalone upstream through FPV, and the rest through the OpenTitan IPs that instantiate them. The lowRISC `fifo_v3` wrapper and the PULP stream cells in `hw/ip/common_cells` are verified through the SRAM tests and waived for now |
| Review        | DESIGN_SPEC_REVIEWED               | Done   | The [SRAM specification][block doc] was reviewed against the Mocha instantiation for this sign-off. It describes the data path, bursts and CHERI tag rules the V1 tests rely on; atomic accesses ([issue #695][atomics]) and the WUSER assertions it asks of the SRAM ([issue #782][wuser asserts]) are out of V1 scope. The open issues where the RTL departs from the specification, a partial strobe still setting the tag ([issue #778][partial strobe]) and tags lost on bursts longer than two beats ([issue #780][burst tags]), are not reached by the V1 tests, which only make full-strobe two-beat capability writes |
| Review        | TESTPLAN_REVIEWED                  | Done   | The [AXI SRAM testplan][] was reviewed for this sign-off. Its V1 testpoints apply to the single AXI port of the Mocha instance; the post-V1 testpoints have no tests yet |
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done   | Error scenarios and stress tests are covered in the [AXI SRAM testplan][], and performance, as a bounded response time, in the [AXI SRAM vPlan][]; the SRAM has no security countermeasures; debug and power are N/A |
| Simulation    | SIM_TB_ENV_CREATED                 | Done   | UVM environment with an AXI manager agent, a reference model of the data and tag memories and a scoreboard |
| Tests         | SIM_SMOKE_TEST_PASSING             | Done   | All V1 testpoints (`axi_sram_rst_sanity`, `axi_sram_write_read`, `axi_sram_tag_write` and `axi_sram_cap_ruser`): 20/20 passed, 5 seeds each, with Xcelium on December 15, 2026 at commit `9e2be26` |
| Regression    | SIM_SMOKE_REGRESSION_SETUP         | Done   | `smoke` regression in `axi_sram_sim_cfg.hjson` selects the four V1 tests; the aggregate Mocha config imports the SRAM simulation config |
| Regression    | SIM_NIGHTLY_REGRESSION_SETUP       | Done   | The SRAM is included in `mocha_sim_cfgs.hjson`; results are published on the [COSMIC reports dashboard][] |
| Coverage      | SIM_COVERAGE_MODEL_ADDED           | Done   | Functional coverage is in [`axi_sram_env_cov.svh`][cov model] |
| Tests         | FPV_MAIN_ASSERTIONS_PROVEN         | N/A    | This V1 sign-off uses simulation |
| Regression    | FPV_REGRESSION_SETUP               | N/A    | No SRAM FPV regression is configured in Mocha |

### V2

*Checklist to be defined - see [stages.md][verification stages].*

### V3

*Checklist to be defined - see [stages.md][verification stages].*

[block doc]: ../ref/arch.md#sram-specification
[stages]: stages.md
[design stages]: stages.md#hardware-ip-block-design-stages
[verification stages]: stages.md#hardware-ip-block-verification-stages
[ram cfg]: https://github.com/lowRISC/mocha/issues/715
[ram prim]: https://github.com/lowRISC/mocha/issues/694
[atomics]: https://github.com/lowRISC/mocha/issues/695
[D1 checklist]: stages.md#d1-design-sign-off-checklist
[d1-commit]: https://github.com/lowRISC/mocha/commit/e9a63add98f273bf0148c27f5f16c219fbc5aaa1
[instantiation]: ../../hw/top_chip/rtl/top_chip_system.sv
[output asserts]: https://github.com/lowRISC/mocha/blob/e9a63add98f273bf0148c27f5f16c219fbc5aaa1/hw/top_chip/rtl/axi_sram.sv#L174-L183
[lint waivers]: ../../hw/top_chip/lint/top_chip_system.vlt
[fusesoc file]: ../../hw/ip/axi_sram/axi_sram.core
[V1 checklist]: stages.md#v1-verification-sign-off-checklist
[v1-commit]: https://github.com/lowRISC/mocha/commit/9e2be267742435276dc2262e3f3f164d5e5e8ce6
[wuser asserts]: https://github.com/lowRISC/mocha/issues/782
[partial strobe]: https://github.com/lowRISC/mocha/issues/778
[burst tags]: https://github.com/lowRISC/mocha/issues/780
[AXI SRAM DV document]: ../../hw/ip/axi_sram/dv/README.md
[AXI SRAM testplan]: ../../hw/ip/axi_sram/data/axi_sram_testplan.hjson
[AXI SRAM vPlan]: ../../hw/ip/axi_sram/data/axi_sram_vplan.hjson
[tb.sv]: ../../hw/ip/axi_sram/dv/tb/tb.sv
[axi_sram_bind.sv]: ../../hw/ip/axi_sram/dv/sva/axi_sram_bind.sv
[cov model]: ../../hw/ip/axi_sram/dv/env/axi_sram_env_cov.svh
[COSMIC reports dashboard]: https://dashboard.reports.lowrisc.org/cosmic/mocha/dashboard.html
