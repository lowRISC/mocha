# Debug Module design verification document

## Goals
- FPV: Verify that the outputs are known when the debug module is disabled.

## Design features

For a design specification of the debug module, please see the [dedicated documentation](../../vendor/pulp_riscv_dbg/doc/debug-system.md).
The debug module in Mocha is wrapped into its own module, which has a debug enable signal that is described in the [architecture documentation](../../../doc/ref/arch.md).

## Testbench architecture

The current testbench is aimed at confirming the behaviour when the debug module is disabled.
We expect the Mocha SoC subsystem to operate mostly with hardware debugging disabled and only to be enabled in case of return to manufacturer.
This means we mainly need to confirm that when the debug module is disabled the outputs have known values which don't affect the rest of the system.

The testbench lives in `hw/top_chip/formal/riscv_debug_module/tb/riscv_debug_module_tb.sv` and proves [the assertions that are inline in the debug module](https://github.com/lowRISC/mocha/blob/5a4369c92ae0f8622d7a3a373bdb2f6375288d6a/hw/top_chip/rtl/riscv_debug_module.sv#L296-L368).
It requires all the assertions that are necessary to end in "Disable_A".i

Currently the testbench drives both the JTAG and the regular logic clocks from the same inputs.
In the future, this should be changed to also exercise the clock domain crossing.

## Build and run tests

The dvsim tool is used for building and running our tests and regressions.
To run the debug module formal property tests, you can use the following command:

```sh
$ dvsim hw/top_chip/formal/top_chip_fpv_ip_cfgs.hjson --select-cfgs riscv_debug_module_fpv
```
