# AXI to TL-UL converter

The AXI to TL-UL converter (`axi_to_tlul`) connects a 64-bit AXI4 subordinate port to a 32-bit TL-UL host port.
Its behaviour is specified in the [AXI to TL-UL converter specification][block doc].
It is a wrapper around existing blocks, chained in this order:
- `axi_dw_converter` from the PULP platform [`axi` repository][pulp axi] at revision [`a256a3b`][pulp hash], which downsizes the 64-bit AXI4 port to 32 bits.
- `axi_cut` from the same repository, which breaks the combinational paths between the downsizer and the next stage.
- `axi_to_mem` from the same repository, which turns each 32-bit AXI4 beat into a memory request. It wraps `axi_to_detailed_mem`, which Mocha patches for the CHERI tag in [`0004_Add_CHERI_support_to_axi_to_mem.patch`][cheri patch] and [`0005_Prevent_partial_capability_reads.patch`][cap read patch]. Its capability checks only exist for 64- and 128-bit data, so at 32 bits no tag is written and every read returns an invalid tag.
- `tlul_adapter_host` from the vendored OpenTitan TL-UL IP, which turns the memory requests into TL-UL accesses and generates their command and data integrity.

In Mocha the block is used to connect to the TL-UL crossbar that connects all the OpenTitan peripherals and a separate one for the ROM so that it can live outside of the peripheral memory space.

The rest of this document contains the design and verification checklists.
For more details on the stages and the current state for each block, please refer to the [stages documentation][stages].

## Design sign-offs

### D1

The sign-off checklist items are described in the [D1 design sign-off checklist][D1 checklist].
This sign-off is based on commit [`aca297f`][d1-commit], plus the output known assertions added with this sign-off.

| Type          | Item                       | Status | Note/Collaterals |
|---------------|----------------------------|--------|------------------|
| Documentation | SPEC_COMPLETED             | Done   | [AXI to TL-UL converter specification][block doc], covering the beat-to-access mapping, response ordering, the supported bursts and the treatment of exclusive and atomic accesses. Some required behaviours are specified but not yet implemented; see FUNC_IMPLEMENTED.
| Documentation | CSR_DEFINED                | Done   | The converter has no registers; it is configured entirely by parameters and the `instr_type_i` input.
| RTL           | CLKRST_CONNECTED           | Done   | Checked on the elaborated Mocha configuration. `clk_i` and `rst_ni` go to all four submodules: `axi_dw_converter`, `axi_cut`, `axi_to_mem` and `tlul_adapter_host`. All of those modules were also checked recursively. The following modules (only parents listed) did not have a clock and reset connected but are confirmed to be combinatorial only: `lzc`, `onehot_to_bin`, `stream_mux`, `stream_join`, `tlul_cmd_intg_gen` and `tlul_rsp_intg_chk`.
| RTL           | IP_TOP                     | Done   | This module is defined in [`axi_to_tlul.sv`][rtl], with its own core file `lowrisc:mocha:axi_to_tlul`.
| RTL           | IP_INSTANTIABLE            | Done   | It is instantiated twice in top chip system, and the top compiles and elaborates in Verilator.
| RTL           | PHYSICAL_MACROS_DEFINED_80 | Done   | No memory macros or analogue components. All buffering is flop-based with the registers and FIFOs having defined sizes.
| RTL           | FUNC_IMPLEMENTED           | Done   | The main functional path is implemented and in use: every peripheral access and every ROM fetch of the Mocha software tests goes through one of the two instances. Three behaviours of the specification are not yet implemented. TL-UL error responses are dropped: `axi_to_mem` ties `mem_err_i` to zero and `err_o` of `tlul_adapter_host` is left open, so a `d_error` gives OKAY rather than an error, which [#829][] tracks. Atomic transactions do not yet get an error either, which [#935][] tracks. Exclusive writes without strobe don't respond with OKAY as specified, which [#947][] tracks.
| RTL           | ASSERT_KNOWN_ADDED         | Done   | Output assertions are [here][output asserts], added with this sign-off. The AXI read and TileLink address and data payloads are covered in the block-level testbench by their respective protocol assertions.
| Code Quality  | LINT_SETUP                 | Done   | Verilator lint target passes with `-Wall` in `top_chip_system.core`. There is a lint waiver for axi_dw_downsizer.sv and other ones covering the PULP AXI IP, resolving these are tracked in [issue #739][#739].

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
| Testbench     | TB_TOP_CREATED                     | Done   | [`tb.sv`][tb] instantiates `axi_to_tlul` with the AXI widths and types of `top_pkg` and a 32-bit TL-UL port, `clk_rst_if` for the clock and reset, the AXI interface of a manager agent on its AXI port, the TL-UL interface of a device agent on its TL-UL port and a pin interface that drives `instr_type_i` |
| Testbench     | PRELIMINARY_ASSERTION_CHECKS_ADDED | Done   | [`axi_mgr_protocol_bind.sv`][mgr bind] and [`axi_sub_protocol_bind.sv`][sub bind] bind the AXI protocol assertions to the AXI port, as manager and as subordinate, and they check that the AXI outputs of the DUT are known. `tlul_assert` checks the TL-UL port, where the DUT is the host |
| Integration   | PRE_VERIFIED_SUB_MODULES_V1        | Waived | `tlul_adapter_host` comes unmodified from the vendored OpenTitan TL-UL IP, with the TL-UL integrity modules it instantiates, and is verified upstream through the IPs that instantiate it, such as `rv_dm` and `dma`. The PULP blocks `axi_dw_converter`, `axi_cut` and `axi_to_mem`, with `axi_to_detailed_mem` and the PULP and `hw/ip/common_cells` cells below them, have no sign-off of their own. They are verified at the widths of this converter through its tests, `axi_to_detailed_mem` also at 64 bits with the CHERI tag through the SRAM tests, and waived for now |
| Review        | DESIGN_SPEC_REVIEWED               | Done   | The [converter specification][block doc], approved in [#948][], was reviewed against the two Mocha instances when the [DV document][dv doc] and the [testplan][] were written in [#950][]. The disagreements found with the RTL are open in [#829][], [#935][] and [#947][] |
| Review        | TESTPLAN_REVIEWED                  | Done   | The [testplan][] was reviewed and approved in [#950][] |
| Review        | STD_TEST_CATEGORIES_PLANNED        | Done   | Error scenarios and stress have V2 testpoints in the [testplan][]. The converter has no registers, interrupt, alert, power management, performance requirement or debug feature |
| Simulation    | SIM_TB_ENV_CREATED                 | Done   | Both agents, the predictor, which takes the AXI transactions of the manager agent, and the scoreboard, which takes the TL-UL monitor and the predictions |
| Tests         | SIM_SMOKE_TEST_PASSING             | Done   | `axi_to_tlul_smoke`: 5/5 passed, 5 seeds, with Xcelium in the nightly of 2026-12-18 at commit [`da783f2`][v1-commit] |
| Regression    | SIM_SMOKE_REGRESSION_SETUP         | Done   | `smoke` regression in [`axi_to_tlul_sim_cfg.hjson`][sim cfg] |
| Regression    | SIM_NIGHTLY_REGRESSION_SETUP       | Done   | The block is included in `mocha_sim_cfgs.hjson`, and its results are published on the [COSMIC reports dashboard][] |
| Coverage      | SIM_COVERAGE_MODEL_ADDED           | Done   | Block-level coverage is in [`axi_to_tlul_env_cov.svh`][cov model], which samples `burst_cg` on each burst completed on the AXI port and `wstrb_cg` on each write beat of a supported burst |
| Tests         | FPV_MAIN_ASSERTIONS_PROVEN         | N/A    | Simulation only |
| Regression    | FPV_REGRESSION_SETUP               | N/A    | Simulation only |

### V2

*Checklist to be defined - see [stages.md][verification stages].*

### V3

*Checklist to be defined - see [stages.md][verification stages].*

[block doc]: ../ref/arch.md#axi-to-tl-ul-converter-specification
[rtl]: ../../hw/ip/axi_to_tlul/rtl/axi_to_tlul.sv
[stages]: stages.md
[D1 checklist]: stages.md#d1-design-sign-off-checklist
[design stages]: stages.md#hardware-ip-block-design-stages
[verification stages]: stages.md#hardware-ip-block-verification-stages
[pulp axi]: https://github.com/pulp-platform/axi
[pulp hash]: https://github.com/pulp-platform/axi/tree/a256a3b86394fedf19e361047fccfdd7f6ef83e4
[cheri patch]: ../../hw/vendor/patches/pulp_axi/0004_Add_CHERI_support_to_axi_to_mem.patch
[cap read patch]: ../../hw/vendor/patches/pulp_axi/0005_Prevent_partial_capability_reads.patch
[d1-commit]: https://github.com/lowRISC/mocha/commit/aca297f4
[output asserts]: ../../hw/ip/axi_to_tlul/rtl/axi_to_tlul.sv#L199-L209
[#739]: https://github.com/lowRISC/mocha/issues/739
[#829]: https://github.com/lowRISC/mocha/issues/829
[#935]: https://github.com/lowRISC/mocha/issues/935
[#947]: https://github.com/lowRISC/mocha/issues/947
[V1 checklist]: stages.md#v1-verification-sign-off-checklist
[v1-commit]: https://github.com/lowRISC/mocha/commit/da783f2fc8348c91705a02415d0765fd3839f626
[dv doc]: ../../hw/ip/axi_to_tlul/dv/README.md
[testplan]: ../../hw/ip/axi_to_tlul/data/axi_to_tlul_testplan.hjson
[tb]: ../../hw/ip/axi_to_tlul/dv/tb/tb.sv
[sim cfg]: ../../hw/ip/axi_to_tlul/dv/axi_to_tlul_sim_cfg.hjson
[COSMIC reports dashboard]: https://dashboard.reports.lowrisc.org/cosmic/mocha/dashboard.html
[#948]: https://github.com/lowRISC/mocha/pull/948
[#950]: https://github.com/lowRISC/mocha/pull/950
[cov model]: ../../hw/ip/axi_to_tlul/dv/env/axi_to_tlul_env_cov.svh
[dv coverage]: ../../hw/ip/axi_to_tlul/dv/README.md#coverage
[mgr bind]: ../../hw/ip/dv/axi_agent/sva/axi_mgr_protocol_bind.sv
[sub bind]: ../../hw/ip/dv/axi_agent/sva/axi_sub_protocol_bind.sv
