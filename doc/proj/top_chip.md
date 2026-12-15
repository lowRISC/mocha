# Top chip

This checklist covers the [verification sign-offs][stages] for the Mocha top level, `top_chip_system`.
The top level has no design stage, and its verification stages are those of [top-level chip verification][top stages].
The [top-level DV document][DV document] describes the testbench, and the [chip testplan][testplan] holds the testpoints.

## Verification sign-offs

### V1

All checklist items refer to the [top-level V1 sign-off checklist][V1 checklist].
This sign-off is based on commit [`a51daa0`][v1-commit].

The IP floor holds: every block of the [status table][current status] is at V1.
The top port interface is verified at the chip level only, by `top_port_interface_smoke`, which checks its registers and its chip ports.
Both firmware modes pass: each V1 testpoint that runs firmware maps a vanilla and a CHERI test.
`axi_driver_smoke`, `tl_xbar_smoke` and `mem_bkdr_access` stub out the CVA6-CHERI core with an AXI manager agent and run no firmware.

| Type          | Item                       | Status | Note/Collaterals |
|---------------|----------------------------|--------|------------------|
| Documentation | TOP_DV_DOC_DRAFTED         | Done   | The [DV document][] covers the [testbench architecture][DV tb] with its diagram and the component on each chip port, the [stimulus strategy][DV stimulus] built on firmware running on CVA6-CHERI, and the chip-level [coverage][DV coverage] intent |
| Review        | TOP_VPLAN_REVIEWED         | Waived | The top-level vPlan, `top_mocha_vplan.hjson`, is not written yet and is planned after V1 ([#54][]) |
| Review        | TOP_TESTPLAN_REVIEWED      | Done   | The [testplan][] has 45 testpoints, 32 of them V1. Each block of the [status table][current status] has at least one, except the AXI to TL-UL converter, which every access to the ROM and the TL-UL peripherals goes through. DV and design reviewed and approved it in [#668][]. Only the software review has not taken place, and it has to be done in V2 |
| Testbench     | TOP_TB_COMPLETED           | Done   | Each chip port except `ethernet_irq_i`, the four DFT controls and the RAM and ROM configuration ports connects in [tb.sv][] to a UVM agent, an interface, a model or a pin driver. `ethernet_irq_i` is tied to 0, since only the FPGA top drives it, `scan_clk_i`, `scan_rst_ni`, `scanmode_i` and `mbist_en_i` hold the chip in functional mode, and the configuration inputs take the default configuration, which the generic RAM and ROM models of simulation ignore. The [port table][DV ports] of the DV document gives the reason for each tie-off |
| Tests         | TOP_BOOT_INFRA_PASSING     | Done   | `test_framework_test` ends on the pass token that SW writes to the SW-DV window, and `test_framework_fail` checks that the fail token fails the test, each in both firmware modes. `dv_log_smoketest` checks the SW log path through the same window |
| Tests         | TOP_ALL_TESTS_PASSING_V1   | Done   | The 32 V1 testpoints map 61 tests. All 69 tests of `top_mocha_sim`, the V1 tests among them, passed in the nightly of December 22, 2026 at [`b32f332`][nightly-commit] on the [COSMIC reports dashboard][]. No RTL, testbench or firmware changed between it and the V1 commit [`a51daa0`][v1-commit] |
| Coverage      | TOP_VPLAN_COVERAGE_V1      | Waived | There are no vPlan items yet, see TOP_VPLAN_REVIEWED |
| Tests         | TOP_INTERRUPT_ROUTING      | Done   | `rv_plic_all_irqs_test` raises each PLIC source driven by a block and checks that CVA6-CHERI sees it on MIP.MEIP and claims its ID. One of them also goes through the machine external interrupt trap. `rv_timer_irq` checks the machine timer interrupt, which reaches the core without the PLIC. Source 31, `ethernet_irq_i`, is driven only on the FPGA |
| Regression    | TOP_SMOKE_REGRESSION_IN_CI | Done   | The COSMIC nightly runs the whole `top_mocha_sim` configuration, every V1 test and the `smoke` regression included, and publishes the results on the [COSMIC reports dashboard][] |
| Regression    | TOP_WEEKLY_REGRESSION      | Done   | The same nightly runs all 69 tests every night |

### V2

*Not started - see the [top-level V2 sign-off checklist][V2 checklist].*

### V3

*Not started - see the [top-level V3 sign-off checklist][V3 checklist].*

[stages]: stages.md
[current status]: stages.md#current-status
[top stages]: stages.md#top-level-chip-verification
[V1 checklist]: stages.md#top-level-v1-sign-off-checklist
[V2 checklist]: stages.md#top-level-v2-sign-off-checklist
[V3 checklist]: stages.md#top-level-v3-sign-off-checklist
[v1-commit]: https://github.com/lowRISC/mocha/commit/a51daa0c3d1ea8b8e786c9ad032c819f0946ebec
[nightly-commit]: https://github.com/lowRISC/mocha/commit/b32f33257d7625d2765117a74672e23e57e93575
[DV document]: ../../hw/top_chip/dv/README.md
[DV tb]: ../../hw/top_chip/dv/README.md#testbench-architecture
[DV ports]: ../../hw/top_chip/dv/README.md#top-level-testbench
[DV stimulus]: ../../hw/top_chip/dv/README.md#stimulus-strategy
[DV coverage]: ../../hw/top_chip/dv/README.md#coverage
[testplan]: ../../hw/top_chip/data/chip_testplan.hjson
[tb.sv]: ../../hw/top_chip/dv/tb/tb.sv
[COSMIC reports dashboard]: https://dashboard.reports.lowrisc.org/cosmic/mocha/dashboard.html
[#54]: https://github.com/lowRISC/mocha/issues/54
[#668]: https://github.com/lowRISC/mocha/pull/668
