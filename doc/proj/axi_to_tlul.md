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

*Not yet started - see [stages.md][verification stages].*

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
