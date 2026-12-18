# CVA6-CHERI

CVA6-CHERI in Mocha is imported from the [lowRISC CVA6-CHERI repo][lowrisc-cva6-cheri], which is in turn forked from the [Capabilities Limited repo][capltd-cva6-cheri].
This signoff is based on commit [0c7b3ad][cva6-cheri-commit].

## Design sign-offs

### D1

| Type          | Item                       | Status | Note/Collaterals |
|---------------|----------------------------|--------|------------------|
| Documentation | SPEC_COMPLETED             | Done   | [The CVA6-CHERI design spec][cva6-cheri-spec] describes the specification for CVA6-CHERI, including links to the parent RISC-V and RISC-V CHERI (Y) specifications.
| Documentation | CSR_DEFINED                | Done   | As the CPU itself, CVA6-CHERI does not have a memory mapped interface for CSRs. The CSRs are defined by the RISC-V specifications listed above and accessed internally within the core.
| RTL           | CLKRST_CONNECTED           | Done   | See the [clock audit][clock-audit]. All clocks and resets are connected as expected up to boundaries with external vendored modules. The HPDCache has been checked separately.
| RTL           | IP_TOP                     | Done   | CVA6-CHERI's top-level `cva6` module is defined in [`cva6.sv`][cva6-top]
| RTL           | IP_INSTANTIABLE            | Done   | CVA6-CHERI's top-level module is instantiated in [`top_chip_system.sv`][cva6-inst-loc].
| RTL           | PHYSICAL_MACROS_DEFINED_80 | Waived | The sizes of caches configured within CVA6 in Mocha are expected to change. This issue is tracked in [Issue 745][cache-size-issue-745].
| RTL           | FUNC_IMPLEMENTED           | Done   | CVA6-CHERI's mainline functionality is implemented. The baseline processor implements the RISC-V specification, and CHERI features are implemented, including manipulating capabilities, enforcing capability checks, and propagating tags and capability metadata throughout the pipeline. This is demonstrating by booting the pure capability CHERI Linux within Mocha, and pure capability CheriBSD in the `COREV_APU` SoC on FGPA.
| RTL           | ASSERT_KNOWN_ADDED         | Done   | These are present in the vendored [`cva6.sv`][cva6-top]. The `rvfi_probes_o` output port is not connected in Mocha and triggers assertions due to a [CVA6-CHERI Issue][cva6-cheri-rvfi-x-issue], so is not covered by ASSERT_KNOWNs in this signoff.
| Code Quality  | LINT_SETUP                 | Done   | Verilator warning waivers are added to [`top_chip_system.vlt`][waivers].

### D2

*Checklist to be defined — see [stages.md][design stages].*

### D3

*Checklist to be defined — see [stages.md][design stages].*

## Verification sign-offs

### V1

This sign-off is based on commit [`c2e5142a`][v1-commit-mocha].
This uses commit [`c1eda9b5`][v1-commit-cva6] of CVA6-CHERI.

| Type          | Item                               | Status      | Note/Collaterals |
|---------------|------------------------------------|-------------|------------------|
| Documentation | DV_DOC_DRAFT_COMPLETED             | Done        | The [CVA6-CHERI DV document][cva6-cheri-dv] describes TestRIG and justifies why and how it is used to verify the core.
| Documentation | TESTPLAN_COMPLETED                 | Done        | The [CVA6-CHERI Testplan][cva6-cheri-testplan] lists the instructions to be tested, as well as higher-level testpoints covering behaviours that are not specific to particular instructions.
| Testbench     | TB_TOP_CREATED                     | Waived      | The testbench exists and runs but is currently in an embargoed repository.
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Not Started | :warning: Peter to review
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | Waived      | The HPDCache does not need to reach high coverage in situ, instead the tag controller verification environment will stress the HPDCache logic. The common cells that are swapped out for lowRISC components are V1 or higher.
| Review        | DESIGN_SPEC_REVIEWED               | Done        | The design specification was reviewed as part of the D1 sign-off.
| Review        | TESTPLAN_REVIEWED                  | Not Started | :warning: To complete once testplan complete
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done        | The testplan describes error scenarios, including exceptions, interrupts and bus errors. It also contains a test for measuring performance and debug behaviour for V2.
| Simulation    | SIM_TB_ENV_CREATED                 | Waived      | The testbench exists is currently in an embargoed repository.
| Tests         | SIM_SMOKE_TEST_PASSING             | Done        | The arithmetic tests for TestRIG are passing.
| Regression    | SIM_SMOKE_REGRESSION_SETUP         | Waived      | This is waived while the testbench is embargoed.
| Regression    | SIM_NIGHTLY_REGRESSION_SETUP       | In Progress | :warning: Must wait until it shows up on the regression [dashboard][]
| Coverage      | SIM_COVERAGE_MODEL_ADDED           | Done        | A coverage model is bound into the design, with initial covergroups and coverpoints defined to cover instructions run architecturally. Further covergroups and coverpoints will be defined to cover microarchitectural behaviours as part of V2.
| Tests         | FPV_MAIN_ASSERTIONS_PROVEN         | N/A         | Simulation-only (though note Sail equivalence proof)
| Regression    | FPV_REGRESSION_SETUP               | N/A         | Simulation-only (though note Sail equivalence proof)

### V2

*Checklist to be defined — see [stages.md][verification stages].*

### V3

*Checklist to be defined — see [stages.md][verification stages].*

[capltd-cva6-cheri]: https://github.com/Capabilities-Limited/cheri-cva6
[lowrisc-cva6-cheri]: https://github.com/lowRISC/cva6-cheri
[cva6-inst-loc]: ../../hw/top_chip/rtl/top_chip_system.sv#L381-L404
[cva6-top]: ../../hw/vendor/cva6_cheri/core/cva6.sv
[waivers]: ../../hw/top_chip/lint/top_chip_system.vlt
[cva6-cheri-spec]: ../ref/cva6-cheri.md
[clock-audit]: cva6-cheri-d1-clock-audit.md
[cache-size-issue-745]: https://github.com/lowRISC/mocha/issues/745
[design stages]: stages.md#design-stages
[verification stages]: stages.md#verification-stages
[cva6-cheri-commit]: https://github.com/lowRISC/cva6-cheri/commit/0c7b3adf3458012210a0612efba72058c1dbd84b
[cva6-cheri-rvfi-x-issue]: https://github.com/Capabilities-Limited/cheri-cva6/issues/152
[cva6-cheri-dv]: ../ref/cva6_cheri_dv.md
[cva6-cheri-testplan]: ../hw/ip/cva6_cheri/data/cva6_cheri_testplan.hjson
[v1-commit-mocha]: https://github.com/lowRISC/mocha/commit/c2e5142a45ac512cbaa3cf276622d44895c3fde2
[v1-commit-cva6]: https://github.com/lowRISC/cva6-cheri/commit/c1eda9b54e7684c2c39926118405f5b1b93e4f17
[dashboard]: https://cosmic-project.lowrisc.org/dashboard/index.html
