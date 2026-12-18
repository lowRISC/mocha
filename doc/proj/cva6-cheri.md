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

This sign-off is based on commit `b28717c4` of the embargoed Mocha repository.
This uses commit [`c1eda9b5`][v1-commit-cva6] of CVA6-CHERI.
Mocha main uses the later commit [`a5a13f02`][main-commit-cva6], which only adds the RAM configuration ports and some elaboration assertions; the tests will move to `a5a13f02`.

| Type          | Item                               | Status      | Note/Collaterals |
|---------------|------------------------------------|-------------|------------------|
| Documentation | DV_DOC_DRAFT_COMPLETED             | Done        | The [CVA6-CHERI DV document][cva6-cheri-dv] describes TestRIG and justifies why and how it is used to verify the core.
| Documentation | TESTPLAN_COMPLETED                 | Done        | The [CVA6-CHERI Testplan][cva6-cheri-testplan] has a testpoint for each TestRIG suite; the V1 testpoints `arith`, `mem`, `control`, `capinspect` and `caparith` map to the TestRIG tests in the embargoed repository.
| Testbench     | TB_TOP_CREATED                     | Waived      | The testbench exists and runs but is currently in an embargoed repository. `cva6_testrig_tb_top.sv` instantiates CVA6-CHERI with the RVFI-DII instruction injector, an AXI SRAM and the RVFI interface.
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Waived      | In the embargoed mocha repo, `cva6_rvfi_if.sv` checks that the RVFI outputs are known; the testbench checks that each test instruction retires once, in DII ID order, and fails a test on which the core stops retiring.
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | Waived      | The HPDCache, CVFPU and `common_cells` have no V1 sign-off. Instead, the V2 `cache`, `capcache`, `atomic`, `capatomic` and `memAmo` testpoints of the [testplan][cva6-cheri-testplan] will cover the HPDCache in the configuration CVA6-CHERI uses, including the user bits and capability AMOs, and the V2 `float` and `double` testpoints will cover CVFPU. The common cells that are swapped out for lowRISC components are V1 or higher, and the other common cells are exercised by every testpoint.
| Review        | DESIGN_SPEC_REVIEWED               | Done        | The design specification was reviewed as part of the D1 sign-off.
| Review        | TESTPLAN_REVIEWED                  | Done        | The testplan is reviewed as part of this sign-off.
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done        | The testplan plans stress, security, interrupt, debug, AXI bus error and performance testpoints for V2, as well as the TestRIG suites for exceptions, speculation constraints and page tables.
| Simulation    | SIM_TB_ENV_CREATED                 | Waived      | The UVM environment with the TestRIG agent, which drives instructions from QuickCheckVEngine over RVFI-DII and returns the RVFI trace to compare with the Sail model currently exists in the embargoed repository.
| Tests         | SIM_SMOKE_TEST_PASSING             | Done        | `cva6_testrig_arith_smoke`, and the tests running the `arith`, `arith64`, `mem`, `mem64`, `control`, `capinspect` and `caparith` suites, passed with Xcelium on December 22, 2026 at commit `b28717c4`.
| Regression    | SIM_SMOKE_REGRESSION_SETUP         | Waived      | The `smoke` regression in `cva6_testrig_sim_cfg.hjson` of the embargoed mocha repo selects `cva6_testrig_arith_smoke`; the aggregate Mocha config of the same repo imports the CVA6-CHERI TestRIG simulation config.
| Regression    | SIM_NIGHTLY_REGRESSION_SETUP       | Done        | The CVA6-CHERI TestRIG results are published on the regression [dashboard][].
| Coverage      | SIM_COVERAGE_MODEL_ADDED           | Waived      | In the embargoed mocha repo, `cva6_testrig_env_cov.svh` covers every RV64I base instruction, sampled from the RVFI trace. Coverage of the extensions, CHERI instructions and microarchitectural behaviours will be added as part of V2.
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
[cva6-cheri-testplan]: ../../hw/ip/cva6_cheri/data/cva6_cheri_testplan.hjson
[v1-commit-cva6]: https://github.com/lowRISC/cva6-cheri/commit/c1eda9b54e7684c2c39926118405f5b1b93e4f17
[main-commit-cva6]: https://github.com/lowRISC/cva6-cheri/commit/a5a13f02a0a102cb8bcd70be030e69b21e44bcde
[dashboard]: https://cosmic-project.lowrisc.org/dashboard/index.html
