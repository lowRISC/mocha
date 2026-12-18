# AXI crossbar

The AXI crossbar is vendored from the PULP platform [`axi` repository][pulp axi] at revision [`a256a3b`][pulp hash], with the local patches in [`hw/vendor/patches/pulp_axi`][patches].
[`0001_Primitives_from_lowRISC_used.patch`][prim patch] modifies `axi_demux.sv`, `axi_demux_simple.sv`, `axi_mux.sv`, `axi_xbar.sv` and `axi_xbar_unmuxed.sv`, and is where the lowRISC prim modules in the CLKRST_CONNECTED row come from.
The documentation for the hardware IP block is located [in the vendored HW directory tree][block doc].
It is a fully connected AXI4 crossbar.
Mocha instantiates it in [`top_chip_system.sv`][instantiation] connecting two hosts to nine devices, with atomics supported and passed through, and the address map that routes the ROM, SRAM, debug memory, mailbox, software-DV window, TileLink crossbar, DRAM, top port interface and the rest of the chip.
D1 scope is this instance. [`chip_mocha_genesys2.sv`][genesys2 instantiation] also instantiates a one-host, one-device crossbar for Ethernet, which is not covered here.

The rest of this document contains the design and verification checklists for the AXI crossbar hardware IP block for the CHERI Mocha top.
For more details on the stages and the current state for each block, please refer to the [stages documentation][stages].

## Design sign-offs

### D1

The sign-off checklist items are described in the [D1 design sign-off checklist][D1 checklist].
This sign-off is based on commit [`97816a0`][d1-commit], the last of the output known assertion commits the waiver below relies on.

| Type          | Item                       | Status | Note/Collaterals |
|---------------|----------------------------|--------|------------------|
| Documentation | SPEC_COMPLETED             | Done   | [AXI crossbar specification][block doc], covering the parameters, ports, address map and ordering rules.
| Documentation | CSR_DEFINED                | Done   | The crossbar has no registers; it is configured entirely by parameters and the address map input.
| RTL           | CLKRST_CONNECTED           | Done   | Modules containing submodules checked: `axi_xbar` in `axi_xbar.sv`, which also declares the unused `axi_xbar_intf` wrapper, `axi_xbar_unmuxed.sv`, and below them `axi_mux`, `axi_demux`, `axi_demux_simple`, `axi_demux_id_counters` (declared in `axi_demux_simple.sv`), `axi_err_slv`, `axi_multicut`, `axi_cut`, `rr_arb_tree`, `fifo_v3`, `prim_fifo_sync`, `counter`, `delta_counter` and `prim_count`. Clocked modules that instantiate nothing further: `spill_register`, `prim_fifo_sync_cnt` (the FIFOs set `Secure` to 0) and `prim_flop`. Modules with neither clock nor reset are confirmed to be purely combinational: `addr_decode`, `axi_id_prepend` and `lzc`. `axi_atop_filter` is not built, as `axi_err_slv` instantiates it only when ATOPs are enabled.
| RTL           | IP_TOP                     | Done   | This module is defined in `axi_xbar.sv`. It has no core file of its own; it is compiled as part of the vendored `axi.core`.
| RTL           | IP_INSTANTIABLE            | Done   | It is instantiated in top chip system; the separate Genesys 2 rest-of-chip instance is outside this sign-off.
| RTL           | PHYSICAL_MACROS_DEFINED_80 | Done   | No memory macros or analogue components. The request and response buffering is flop-based.
| RTL           | FUNC_IMPLEMENTED           | Done   | All functionality already implemented. Atomics are disabled at the instantiation, meaning that they are passed through the xbar, but not explicitly handled in the xbar.
| RTL           | ASSERT_KNOWN_ADDED         | Waived | The crossbar carries whatever the attached blocks drive, so the known checks on their outputs are sufficient and crossbar-level assertions would be redundant. Assertions were proposed and rejected on this basis in [pull request #734][assertions pr].
| Code Quality  | LINT_SETUP                 | Done   | Verilator lint target with `-Wall` in `top_chip_system.core`. The blanket PULP AXI waivers in [top_chip_system.vlt][lint waivers] cover this file. They are shared with the other PULP AXI blocks and cannot be dropped on the crossbar's account. With them disabled the crossbar's own sources report only the DECLFILENAME warnings for the `axi_xbar_intf` and `axi_xbar_unmuxed_intf` wrappers declared alongside their modules. `chip_mocha_genesys2.core` has no lint target, so this evidence covers the `top_chip_system` instance only.

### D2

*Checklist to be defined - see [stages.md][design stages].*

### D3

*Checklist to be defined - see [stages.md][design stages].*

## Verification sign-offs

### V1

All checklist items refer to the [V1 verification sign-off checklist][V1 checklist].
This sign-off is based on commit [`da783f2`][v1-commit] (nightly 2026-12-18).

| Type          | Item                               | Status | Note/Collaterals |
|---------------|------------------------------------|--------|------------------|
| Documentation | DV_DOC_DRAFT_COMPLETED             | Done   | [DV document][dv doc] |
| Documentation | TESTPLAN_COMPLETED                 | Done   | [Testplan][testplan] defines the V1 smoke test and the V2 testpoints. The functional coverage plan is in the [Coverage section][dv coverage] of the DV document |
| Testbench     | TB_TOP_CREATED                     | Done   | [`tb.sv`][tb] instantiates `axi_xbar` with the configuration and the address map of `u_axi_xbar` in `top_chip_system.sv`, `clk_rst_if` for the clock and reset, and the AXI interfaces of a manager agent on each host port and of a subordinate agent on each device port |
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Done   | [`axi_mgr_protocol_bind.sv`][mgr bind] and [`axi_sub_protocol_bind.sv`][sub bind] bind the AXI protocol assertions to every port, as manager and as subordinate. They check that the outputs of the DUT are known, except the USER, AxPROT, AxQOS and AxREGION signals, which the scoreboard compares across the crossbar |
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | Waived | The OpenTitan primitives `prim_fifo_sync`, `prim_count` and `prim_flop`, which [patch 0001][prim patch] brings in, are unmodified in Mocha. `prim_count` and `prim_fifo_sync` are verified standalone upstream through FPV, and `prim_flop` through the OpenTitan IPs that instantiate it. The PULP cells of the vendored `axi` repository and of `hw/ip/common_cells`, which holds the lowRISC wrappers around these primitives, have no sign-off of their own. They are verified through the crossbar tests and waived for now |
| Review        | DESIGN_SPEC_REVIEWED               | Done   | The [PULP crossbar documentation][block doc] was reviewed against the configuration and the address map of the Mocha instance when the [DV document][dv doc] and the [testplan][] were written in [#966][] |
| Review        | TESTPLAN_REVIEWED                  | Done   | The [testplan][] was reviewed and approved in [#966][] |
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done   | Error scenarios and stress have V2 testpoints in the [testplan][]. The crossbar has no registers, interrupt, power management, performance requirement or debug feature |
| Simulation    | SIM_TB_ENV_CREATED                 | Done   | The agents of all ports, the predictor and the scoreboard, which takes the monitors of all ports |
| Tests         | SIM_SMOKE_TEST_PASSING             | Done   | `axi_xbar_smoke`: 5/5 passed, 5 seeds, with Xcelium in the nightly of 2026-12-18 at commit [`da783f2`][v1-commit] |
| Regression    | SIM_SMOKE_REGRESSION_SETUP         | Done   | `smoke` regression in [`axi_xbar_sim_cfg.hjson`][sim cfg] |
| Regression    | SIM_NIGHTLY_REGRESSION_SETUP       | Done   | The block is included in `mocha_sim_cfgs.hjson`, and its results are published on the [COSMIC reports dashboard][] |
| Coverage      | SIM_COVERAGE_MODEL_ADDED           | Done   | Block-level coverage is in [`axi_xbar_env_cov.svh`][cov model], which samples `route_cg` with the host port, the device or the decode error, and the direction of each transaction |
| Tests         | FPV_MAIN_ASSERTIONS_PROVEN         | N/A    | Simulation only |
| Regression    | FPV_REGRESSION_SETUP               | N/A    | Simulation only |

### V2

*Checklist to be defined - see [stages.md][verification stages].*

### V3

*Checklist to be defined - see [stages.md][verification stages].*

[block doc]: ../../hw/vendor/pulp_axi/doc/axi_xbar.md
[stages]: stages.md
[design stages]: stages.md#hardware-ip-block-design-stages
[verification stages]: stages.md#hardware-ip-block-verification-stages
[pulp axi]: https://github.com/pulp-platform/axi
[pulp hash]: https://github.com/pulp-platform/axi/tree/a256a3b86394fedf19e361047fccfdd7f6ef83e4
[D1 checklist]: stages.md#d1-design-sign-off-checklist
[d1-commit]: https://github.com/lowRISC/mocha/commit/97816a09b4bff4fa48c12e586a0fa71a1698836e
[instantiation]: https://github.com/lowRISC/mocha/blob/da783f2fc8348c91705a02415d0765fd3839f626/hw/top_chip/rtl/top_chip_system.sv#L401
[genesys2 instantiation]: https://github.com/lowRISC/mocha/blob/da783f2fc8348c91705a02415d0765fd3839f626/hw/top_chip/rtl/chip_mocha_genesys2.sv#L563
[patches]: ../../hw/vendor/patches/pulp_axi
[prim patch]: ../../hw/vendor/patches/pulp_axi/0001_Primitives_from_lowRISC_used.patch
[assertions pr]: https://github.com/lowRISC/mocha/pull/734
[lint waivers]: ../../hw/top_chip/lint/top_chip_system.vlt#L60-L69
[V1 checklist]: stages.md#v1-verification-sign-off-checklist
[v1-commit]: https://github.com/lowRISC/mocha/commit/da783f2fc8348c91705a02415d0765fd3839f626
[dv doc]: ../../hw/ip/axi_xbar/dv/README.md
[testplan]: ../../hw/ip/axi_xbar/data/axi_xbar_testplan.hjson
[tb]: ../../hw/ip/axi_xbar/dv/tb/tb.sv
[sim cfg]: ../../hw/ip/axi_xbar/dv/axi_xbar_sim_cfg.hjson
[COSMIC reports dashboard]: https://dashboard.reports.lowrisc.org/cosmic/mocha/dashboard.html
[#966]: https://github.com/lowRISC/mocha/pull/966
[cov model]: ../../hw/ip/axi_xbar/dv/env/axi_xbar_env_cov.svh
[dv coverage]: ../../hw/ip/axi_xbar/dv/README.md#coverage
[mgr bind]: ../../hw/ip/dv/axi_agent/sva/axi_mgr_protocol_bind.sv
[sub bind]: ../../hw/ip/dv/axi_agent/sva/axi_sub_protocol_bind.sv
