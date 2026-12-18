# AXI RISC-V atomics

The AXI RISC-V atomics adapter is vendored from [PULP][block doc], with two CHERI changes that carry 16-byte capabilities in exclusive accesses and in AtomicSwap.
It sits on the DRAM path of [top_chip_system.sv][instantiation], between the DRAM port of the main crossbar and the tag controller.
It turns the exclusive accesses (LR/SC) and atomic transactions (AMOs) of the CPU into plain AXI accesses, so the DRAM behind it needs no support for either.

The rest of this document contains the checklists for the AXI RISC-V atomics hardware IP block for the CHERI Mocha top.
For more details on the stages and the current state for each block, please refer to the [stages documentation][stages].

## Design sign-offs

### D1

The sign-off checklist items are described in the [D1 design sign-off checklist][D1 checklist].
This sign-off is based on commit [`76e9332b`][d1-commit], plus the output known assertions added with this sign-off.

| Type          | Item                       | Status      | Note/Collaterals |
|---------------|----------------------------|-------------|------------------|
| Documentation | SPEC_COMPLETED             | Done        | [RISC-V atomics adapter specification][block doc], covering the supported vanilla atomics operations and RISC-V extension. Two changes add support for LR.Y, SC.Y and AMOSWAP.Y instructions from the RISC-V CHERI specification (RVY).
| Documentation | CSR_DEFINED                | Done        | This adapter has no CSRs; it is configured entirely by parameters.
| RTL           | CLKRST_CONNECTED           | Done        | Modules containing submodules checked: `axi_riscv_atomics_wrap`, `axi_riscv_atomics`, `axi_riscv_amos`, `axi_riscv_lrsc`, `axi_res_tbl`, `stream_arbiter`, `stream_arbiter_flushable` and `rr_arb_tree`. Modules without clocks and resets are confirmed to be purely combinational: `axi_riscv_amos_alu` and `lzc`.
| RTL           | IP_TOP                     | Done        | This module is defined in [`axi_riscv_atomics_wrap.sv`][rtl] which is provided by the fusesoc core `cosmic:pulp:axi_riscv_atomics`.
| RTL           | IP_INSTANTIABLE            | Done        | This module is instantiated in [`top_chip_system.sv`][instantiation]. This top compiles and elaborates in Verilator.
| RTL           | PHYSICAL_MACROS_DEFINED_80 | Done        | This module has no memory macros or analogue components. There is no FIFO in this module.
| RTL           | FUNC_IMPLEMENTED           | Done        | All functionality already implemented. All DRAM accesses pass through this module.
| RTL           | ASSERT_KNOWN_ADDED         | Done        | Output assertions are [in `axi_riscv_atomics_wrap.sv`][output asserts], added with this sign-off. Subordinate `r_data` and manager `w_data` are not checked to allow uninitialised reads.
| Code Quality  | LINT_SETUP                 | Done        | Verilator lint target with `-Wall` in `top_chip_system.core` passes. [7 lint waivers][lint waivers] were added for the RISC-V atomics adapter.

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

[block doc]: ../../hw/vendor/axi_riscv_atomics/README.md
[instantiation]: ../../hw/top_chip/rtl/top_chip_system.sv
[stages]: stages.md
[design stages]: stages.md#hardware-ip-block-design-stages
[D1 checklist]: stages.md#d1-design-sign-off-checklist
[d1-commit]: https://github.com/lowRISC/mocha/commit/76e9332b18883409793eb67f09630f2fa7daa806
[rtl]: ../../hw/vendor/axi_riscv_atomics/src/axi_riscv_atomics_wrap.sv
[output asserts]: https://github.com/lowRISC/axi_riscv_atomics/blob/557178686518f108037e6bc4f52e87f152f69a94/src/axi_riscv_atomics_wrap.sv#L153-L197
[lint waivers]: https://github.com/lowRISC/mocha/blob/76e9332b18883409793eb67f09630f2fa7daa806/hw/top_chip/lint/top_chip_system.vlt#L217-L224
[verification stages]: stages.md#hardware-ip-block-verification-stages
