# Tag Controller

The tag controller in Mocha is imported from Capabilities Limited's tag controller [repository][axi_cheri_tagcontroller] at revision [`30d9d69`][vendored hash], the HPDCache-based version with a hierarchical tag table.
The D1 sign-off below was made at the earlier revision [`173646d`][tagctrl hash].
The documentation for the hardware IP block is provided as part of the upstream repository under [`/docs/tag_controller.adoc`][tagctrl_doc].

The rest of this document contains the design and verification checklists for the Tag Controller hardware IP block for the CHERI Mocha top.
For more details on the stages and the current state for each block, please refer to the [stages documentation][stages].

## Design sign-offs

### D1

This sign-off is based on commit [`73fd5c8`][d1-commit].

| Type          | Item                       | Status | Note/Collaterals |
|---------------|----------------------------|--------|------------------|
| Documentation | SPEC_COMPLETED             | Done   | The High-Level Overview in [`/docs/tag_controller.adoc`][tagctrl_doc] applies to the vendored revision, and the cache behaviour is documented in the PULP LLC's [`axi_llc.md`][llc doc]. The rest of that document postdates `173646d` and describes the newer [HPDCache](https://github.com/Capabilities-Limited/cv-hpdcache)-based version: its Unconfigured, Zeroing, Serving and Flushing states, entered through start, resume and stop commands on the config port, do not exist here, where the only FSM is the LLC flush FSM in `axi_tagctrl_config.sv`.
| Documentation | CSR_DEFINED                | Done   | The registers as built are the 18 defined in the PULP LLC's [`axi_llc_regs.hjson`][llc regs], instantiated through `axi_llc_reg_top` in `axi_tagctrl_reg_wrap.sv`: `CFG_SPM_LOW`/`CFG_SPM_HIGH` and `CFG_FLUSH_LOW`/`CFG_FLUSH_HIGH` are read-write, `COMMIT_CFG` is `rw1s`, and the remaining 13 are read-only. Mocha ties `conf_req_i` to `'0` at the [instantiation][conf tie-off], so software cannot reach any of them. The [Programmer's Model & Software Interface][tag_ctrl_doc_progmod] section of the upstream document describes the newer tag controller's interface instead, and is to be reconciled when that version is integrated.
| RTL           | CLKRST_CONNECTED           | Done   | The clock and reset are driven into the toplevel from [`top_chip_system.sv`][instantiation]. Modules containing submodules checked: `axi_tagctrl_reg_wrap.sv`, `axi_tagctrl_top.sv`, `axi_tagctrl_config.sv`, `axi_tagctrl_r.sv`, `axi_tagctrl_w.sv`, `axi_tagc_read_unit.sv`, `axi_tagc_write_unit.sv`, `axi_tagctrl_data_way.sv`, `axi_tagctrl_ways.sv`, `axi_llc_tag_store.sv`, `eviction_refill/axi_llc_r_master.sv`, `axi_llc_hit_miss.sv`, `axi_llc_evict_unit.sv`, `axi_llc_refill_unit.sv` and `axi_llc_merge_unit.sv`. `axi_tagctrl_ax.sv` takes a clock and reset and instantiates nothing further. Modules without clocks and resets are confirmed to be purely combinational: `axi_id_prepend`, `lzc`, `onehot_to_bin`, `prim_subreg_arb`, `stream_demux` and `sub_per_hash`.
| RTL           | IP_TOP                     | Done   | The tag controller's toplevel module is defined in [`/hw/vendor/tagctrl/src/axi_tagctrl_reg_wrap.sv`](/hw/vendor/tagctrl/src/axi_tagctrl_reg_wrap.sv)
| RTL           | IP_INSTANTIABLE            | Done   | The tag controller's toplevel module is instantiated in [`/hw/top_chip/rtl/top_chip_system.sv`](/hw/top_chip/rtl/top_chip_system.sv).
| RTL           | PHYSICAL_MACROS_DEFINED_80 | Done   | The macros as instantiated are all `prim_ram_1p`, fixed by the `SetAssociativity` of 8, `NumLines` of 128 and `NumBlocks` of 4 at the top: eight data macros of 512 entries by 64 bits in `axi_tagctrl_data_way.sv`, and eight tag macros of 128 entries by 54 bits in `axi_llc_tag_store.sv`, totalling 32 KiB of data and 6.75 KiB of tag storage. The new hierarchical tag controller is expected to be 6 KiB instead (4 KiB leaf cache, 2 KiB directory/root cache); any synthesis flow run after it is integrated must substitute those sizes to get an accurate area.
| RTL           | FUNC_IMPLEMENTED           | Done   | The tag controller's functionality is implemented. Tagged requests can be served, and the tag controller can effectively bridge between a tag aware memory subsystem and a tag unaware one. The tag controller from commit [`173646d`][tagctrl hash] was used to successfully boot cheriBSD on the Genesys2 board, on the COREV_APU platform. Planned improvements exist, specifically in the recent HPDCache-based version of the tag controller.
| RTL           | ASSERT_KNOWN_ADDED         | Done   | Assertion that the output of the toplevel module are known were added to [`/hw/vendor/tagctrl/src/axi_tagctrl_reg_wrap.sv`](/hw/vendor/tagctrl/src/axi_tagctrl_reg_wrap.sv).
| Code Quality  | LINT_SETUP                 | Done   | Verilator warning waivers are added to [`/hw/top_chip/lint/top_chip_system.vlt`](/hw/top_chip/lint/top_chip_system.vlt#L150) tag controller and the PULP LLC. The Lint setup will need updating before D2 which is tracked in [this issue](https://github.com/lowRISC/mocha/issues/742).

### D2

*Checklist to be defined - see [stages.md][design stages].*

### D3

*Checklist to be defined - see [stages.md][design stages].*

## Verification sign-offs

### V1

All checklist items refer to the [V1 verification sign-off checklist][V1 checklist].
This sign-off is based on commit [`17f9f8f`][v1-commit] (nightly of December 21, 2026).

| Type          | Item                               | Status | Note/Collaterals |
|---------------|------------------------------------|--------|------------------|
| Documentation | DV_DOC_DRAFT_COMPLETED             | Done   | [Tag controller DV document][] describes the goals, specification gaps, testbench architecture, stimulus, coverage and checking strategy |
| Documentation | TESTPLAN_COMPLETED                 | Done   | The [Tag controller testplan][] has V1 testpoints for the basic operation of the tag controller, and post-V1 testpoints for its other features, error handling, performance and stress. The functional coverage plan is the [Functional coverage][dv coverage] table of the DV document, which maps each covergroup to its testpoints |
| Testbench     | TB_TOP_CREATED                     | Done   | [tb.sv][] instantiates the clock and reset, an AXI manager interface on each subordinate and a simulated memory on the untagged manager along with the tag controller DUT, in a standalone build and in a build with the parameters of the Mocha instance |
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Done   | The AXI agent binds the manager and subordinate protocol assertions into the interfaces of both subordinates and the untagged manager; the tag controller RTL checks that outputs are known after reset |
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | Done   | The HPDCache instances of the tag lookup engine, the PULP AXI cells and the lowRISC `fifo_v3` wrapper are verified through the tag controller tests, as the [Tag controller DV document][] describes, and `prim_fifo_sync` is verified standalone upstream through FPV |
| Review        | DESIGN_SPEC_REVIEWED               | Done   | The [tag controller specification][spec] was reviewed against the Mocha instantiation for this sign-off. It describes the register map, the start sequence and the tag rules the V1 tests rely on; Mocha ties off the configuration port and starts and locks the controller from reset, which the Mocha build of the testbench reproduces. The gaps and contradictions it leaves are listed in the DV document, tracked upstream and in [issue #995][revendor issue], and are out of V1 scope |
| Review        | TESTPLAN_REVIEWED                  | Done   | The [Tag controller testplan][] was reviewed for this sign-off. Its V1 testpoints apply to the standalone build, and the tag round trip and static configuration testpoints also to the Mocha build; the post-V1 testpoints have no tests yet |
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done   | Error scenarios, performance and stress tests are covered in the [Tag controller testplan][]; the tag controller has no security countermeasures; debug and power are N/A |
| Simulation    | SIM_TB_ENV_CREATED                 | Done   | UVM environment with an AXI manager agent per subordinate, a monitor on the untagged manager, a reference model of the specification and a scoreboard |
| Tests         | SIM_SMOKE_TEST_PASSING             | Done   | The `smoke` tests passed 10/10 and all V1 tests 35/35, 5 seeds each, with Xcelium on December 19, 2026, and the nightly of December 21, 2026 passed 19/19, at commit [`17f9f8f`][v1-commit] |
| Regression    | SIM_SMOKE_REGRESSION_SETUP         | Done   | `smoke` regression in [`tagctrl_sim_cfg.hjson`][sim cfg] selects `tagctrl_reset_state` and `tagctrl_tag_roundtrip`, and `v1` selects all V1 tests; the aggregate Mocha config imports the tag controller simulation config |
| Regression    | SIM_NIGHTLY_REGRESSION_SETUP       | Done   | The tag controller is included in `mocha_sim_cfgs.hjson`; results are published on the [COSMIC reports dashboard][] |
| Coverage      | SIM_COVERAGE_MODEL_ADDED           | Done   | Functional coverage is in [`tagctrl_env_cov.svh`][cov model] |
| Tests         | FPV_MAIN_ASSERTIONS_PROVEN         | N/A    | This V1 sign-off uses simulation |
| Regression    | FPV_REGRESSION_SETUP               | N/A    | No tag controller FPV regression is configured in Mocha |

### V2

*Checklist to be defined - see [stages.md][verification stages].*

### V3

*Checklist to be defined - see [stages.md][verification stages].*

[axi_cheri_tagcontroller]: https://github.com/Capabilities-Limited/axi_cheri_tagcontroller
[d1-commit]: https://github.com/lowRISC/mocha/commit/73fd5c8214f536fd7349ba1ff7da3c53eace842e
[instantiation]: ../../hw/top_chip/rtl/top_chip_system.sv#L1301-L1302
[conf tie-off]: ../../hw/top_chip/rtl/top_chip_system.sv#L1308
[llc doc]: ../../hw/vendor/pulp_axi_llc/doc/axi_llc.md
[llc regs]: ../../hw/vendor/pulp_axi_llc/data/axi_llc_regs.hjson
[stages]: stages.md
[design stages]: stages.md#hardware-ip-block-design-stages
[verification stages]: stages.md#hardware-ip-block-verification-stages
[tagctrl hash]: https://github.com/Capabilities-Limited/axi_cheri_tagcontroller/tree/173646d5947d09bcb27f6ae3817ae7f6d3c1f6a9
[tagctrl_doc]: https://github.com/Capabilities-Limited/axi_cheri_tagcontroller/blob/ea82870f2619bd092d4f7b52ef66513f67fa8e35/docs/tag_controller.adoc
[tag_ctrl_doc_progmod]: https://github.com/Capabilities-Limited/axi_cheri_tagcontroller/blob/ea82870f2619bd092d4f7b52ef66513f67fa8e35/docs/tag_controller.adoc#5-programmers-model--software-interface
[vendored hash]: https://github.com/Capabilities-Limited/axi_cheri_tagcontroller/tree/30d9d6981c507ae8a3e422c2d6323db0ede549c2
[V1 checklist]: stages.md#v1-verification-sign-off-checklist
[v1-commit]: https://github.com/lowRISC/mocha/commit/17f9f8f10dbfd50b0c164258b0272e93b2426e00
[spec]: ../../hw/vendor/tagctrl/docs/tag_controller.adoc
[revendor issue]: https://github.com/lowRISC/mocha/issues/995
[Tag controller DV document]: ../../hw/ip/tagctrl/dv/README.md
[dv coverage]: ../../hw/ip/tagctrl/dv/README.md#functional-coverage
[Tag controller testplan]: ../../hw/ip/tagctrl/data/tagctrl_testplan.hjson
[tb.sv]: ../../hw/ip/tagctrl/dv/tb/tb.sv
[cov model]: ../../hw/ip/tagctrl/dv/env/tagctrl_env_cov.svh
[sim cfg]: ../../hw/ip/tagctrl/dv/tagctrl_sim_cfg.hjson
[COSMIC reports dashboard]: https://dashboard.reports.lowrisc.org/cosmic/mocha/dashboard.html
