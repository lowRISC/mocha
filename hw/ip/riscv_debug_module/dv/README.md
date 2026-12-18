<!--
Copyright lowRISC and contributors (COSMIC project).
Licensed under the Apache License, Version 2.0, see LICENSE for details.
SPDX-License-Identifier: Apache-2.0
-->

# Debug module DV document

This document is the block-level verification strategy for the debug module.
It describes the testbench architecture, the origin of each component, the stimulus, the coverage model and the checking, and how to run the tests.
The [testplan][testplan section] holds the testpoints and the [vPlan][vplan section] holds the features to verify with their coverage, so neither is restated here.

## Goals

- Verify `riscv_debug_module`, the wrapper of the vendored PULP `dm_top` and `dmi_jtag` with the parameters of its instance in `top_chip_system.sv`, through dynamic simulation with a UVM testbench.
- Run the tests of the [testplan][testplan section] towards closing the [vPlan][vplan section] items and code coverage on the wrapper and its sub-modules.
- Build the environment so that a top-level testbench reuses it to observe the debug module.

The formal testbench of the wrapper, `riscv_debug_module_fpv` in `hw/top_chip/formal/riscv_debug_module/`, proves the assertions of the wrapper that hold while debug is disabled.
This document covers it under [Assertions][assertions section].

## Current status

This document is the specification of the complete DV environment, not a record of its current state.
Parts of it are not in the tree yet.
The stage reached and its checklist are recorded on the [debug module page].
The stages and their checklists are defined in [stages.md][verification stages].

## Design features

These documents describe the design, and this document does not restate them:

- The RISC-V Debug Specification 0.13.2 ([debug spec]): reset control (3.2), halting and resuming (3.5), abstract commands (3.6), the program buffer (3.7), the System Bus Access block (3.9), the Debug Module registers (3.12) and the JTAG Debug Transport Module (6.1).
- The PULP documentation of the [debug system][block doc]: the registers it implements and their reset values, the core interface, the DMI, the [debug memory map][memory map] and the JTAG DTM.
- The vendored revision, in `hw/vendor/pulp_riscv_dbg.lock.hjson`, and the local patches under `hw/vendor/patches/pulp_riscv_dbg/`: the wider DMI address, the acknowledgement of the non-debug module reset and the known-value assertions.
- The [architecture document][arch doc] for the debug enable pin and the reset request to the reset manager.
- `hw/top_chip/rtl/riscv_debug_module.sv` for the ports of the wrapper, and `top_chip_system.sv` for the parameters of `u_riscv_debug_module`: the CVA6 configuration of the AXI adapter, a 64-bit bus and one hart, and the debug memory base address.

The expected results come from these documents only.
Where the RTL disagrees with them, the test fails and the disagreement is raised as an issue.

## Specification gaps

The specifications leave some results open.
[#980] lists them, one numbered item each, and the decisions go on the [debug module page].
Once an item is decided, the predictor follows the decision.
Until then:

- Where a specification and the RTL disagree, the predictor follows the specification, so a test that reaches the item fails.
- Where the specifications are silent, the predictor takes the result of the RTL, because its model needs one to stay in step with the design.
  The vPlan counts no coverage for that result, so nothing is signed off on the RTL alone.

The code that depends on an item carries `TODO(#980, item N)`, with N the number of the item.

## Out of scope

- The integration of the block in a system: the routing of its two AXI ports through the crossbar, the reset manager that answers the reset request, the debug reset domain and the pin that drives `debug_en_i`.
  The top-level testplan covers them.
- The hart.
  The testbench plays the hart on the device port with the writes and reads of the [debug ROM][memory map] protocol, and does not execute the ROM, the program buffer or the debug CSRs.
- The DFT inputs `testmode_i` and `test_rst_ni`, held inactive.
- The sub-modules on their own: the PULP `dm_csrs`, `dm_sba`, `dm_mem`, `dmi_jtag`, `dmi_cdc` and `dmi_jtag_tap`, the CVA6 `axi_adapter` and the PULP `axi_to_mem`.
  They are verified here through the ports of the wrapper.

## Testbench architecture

The environment is plain UVM.
It drives the JTAG port with the vendored [JTAG agent][jtag agent] and infers the DMI and system bus accesses with the vendored [JTAG DMI monitors][jtag dmi agent], answers the host port and drives the device port with the [AXI agent], and builds everything else on `uvm_pkg` classes.
The register models of the DTM and of the DMI come with the vendored agents, whose `dv_base_reg` classes extend `uvm_reg`.

### Block diagram

![Debug module block-level testbench][tb diagram]

Each box carries its origin, with the meaning given in the [component table].

### Verification components

The components come from three sources:

- **Reuse**: taken as it is.
- **Reuse and extend**: a shared component, extended for every environment that uses it.
- **Build**: written for this environment.

The last column says which components a passive environment keeps, as when it runs inside a top-level testbench.

| Component | Origin | Location | Kept in passive mode |
| :---- | :---- | :---- | :---- |
| `riscv_debug_module_base_test`, the tests derived from it and their knob classes | Build | `tests/` | No |
| `riscv_debug_module_seq_cfg`, the stimulus knobs, randomized once per run | Build | `seq_lib/` | No |
| Debugger steps, hart steps, `riscv_debug_module_main_vseq` and the test sequences | Build | `seq_lib/` | No |
| `riscv_debug_module_env` and `riscv_debug_module_env_cfg` | Build | `env/` | Yes |
| `riscv_debug_module_pins_monitor`, which samples the enable, reset and request pins of the wrapper | Build | `env/` | Yes |
| `riscv_debug_module_predictor`, with its model `riscv_debug_module_dm_state` and its expectation `riscv_debug_module_exp_item` | Build | `env/` | Yes |
| `riscv_debug_module_scoreboard` | Build | `env/` | Yes |
| `riscv_debug_module_env_cov`, the functional coverage model | Build | `env/` | Yes |
| `riscv_debug_module_sys_mem`, the memory of the subordinate agent on the host port | Build | `env/` | No |
| `jtag_agent`, the debugger on the TAP, with `jtag_dtm_reg_block`, the model of the DTM registers, its monitor extended to publish nothing for an IR or DR update with no shift | Reuse and extend | [`jtag_agent`][jtag agent] | Monitor only |
| `jtag_dmi_monitor`, which infers each DMI access from the scans of the DMI register, extended to drop the access in flight on `dmihardreset`, and `jtag_dmi_reg_block`, the model of the DMI registers | Reuse and extend | [`jtag_dmi_agent`][jtag dmi agent] | Yes |
| `sba_access_monitor`, which infers each system bus access from the DMI accesses to the SBA registers, extended for 64-bit accesses and addresses above 32 bits | Reuse and extend | [`jtag_dmi_agent`][jtag dmi agent] | Yes |
| `jtag_rv_debugger`, the debugger steps over the DMI register model | Reuse | [`jtag_dmi_agent`][jtag dmi agent] | No |
| `axi_sub_agent` on the host port, the system bus, and `axi_mgr_agent` on the device port, the hart, whose monitors report a W beat left with no AW at the end of the test (#938) | Reuse and extend | [`hw/ip/dv/axi_agent`][axi agent] | Monitor only, as `axi_agent` |
| `axi_vip_if`, one per AXI port | Reuse | `hw/ip/dv/axi_agent/axi_vip` | Yes |
| `axi_mgr_protocol_sva_if` and `axi_sub_protocol_sva_if`, bound into every `axi_if` | Reuse | `hw/ip/dv/axi_agent/sva` | Yes |
| `jtag_if`, `jtag_mon_if`, `pins_if` and `clk_rst_if` | Reuse | [`common_ifs`][common_ifs] and [`jtag_agent`][jtag agent] | All four: a passive JTAG agent still takes a `jtag_if` for its reset |
| `dv_report_server` and the `dv_utils` macros | Reuse | [`dv_utils`][dv_utils] | Macros only |
| `debug_rom`, the generated image of the debug ROM, instantiated as the reference of the ROM reads | Reuse | `hw/vendor/pulp_riscv_dbg/debug_rom` | No |

### Top level testbench

`tb/tb.sv` instantiates:

- `clk_rst_if`, the clock and reset of the wrapper, published in `uvm_config_db` as `clk_rst_vif`.
- The DUT `riscv_debug_module` as `dut`, with the parameters of `u_riscv_debug_module` in `top_chip_system.sv`: the CVA6 configuration built as the top builds it, and `XLen` from it.
- `jtag_if`, the TAP pins, held in test reset until a sequence takes JTAG, published as `vif` in the scope of the JTAG agent.
- One `axi_vip_if` in subordinate mode on the host port and one in manager mode on the device port, each with the types and the widths of that port.
- `pins_if`, the control and status pins of the wrapper: `debug_en_i`, `ndmreset_ack_i`, `testmode_i` and `test_rst_ni`, which the environment drives, and `debug_req_o`, `ndmreset_req_o` and `debug_en_o`, which it observes, published as `pins_vif`.
- A second instance of the generated `debug_rom`, whose image is the reference for the reads of the debug ROM.
  The wrapper places the debug module above address 0, so the module uses the ROM with two scratch registers.
  The bench checks that the module delivers the generated image at the right addresses, and the generation of the image from `debug_rom.S` is outside its scope.
- A tracker of the TAP state, from TMS, which checks that the DUT drives TDO with a known value on each rising edge of TCK while the TAP shifts, before the two-state copy of the agent loses a Z or an X.

It hands the test the debug memory base address and the ROM image through the configuration database, so a top-level testbench hands its own.
The hart information is not taken from the wrapper: the predictor expects the value that the PULP documentation requires for this configuration.
`riscv_debug_module_sim_cfg.hjson` compiles the bind modules listed in `sim_tops`, `axi_mgr_protocol_bind` and `axi_sub_protocol_bind`, which bind the AXI protocol assertions into every `axi_if`, and defines `USE_DMI_INTERFACE`, which gives the DTM register model the DMI address width that the agent shifts, as the top does.

### Environment configuration

The test creates `riscv_debug_module_env_cfg`, fills it, and hands it to the environment before `build_phase`.
It holds:

- `clk_rst_vif`, `pins_vif`, and `m_jtag_agent_cfg`, the configuration of the JTAG agent with its `jtag_dtm_reg_block`.
- `jtag_dmi_ral`, the `jtag_dmi_reg_block` of the DMI registers, built by `initialize()` with the frontdoor of the JTAG agent on every register and the reset values of this instance: the hart information, the data count, the program buffer size and the system bus widths.
  The predictor is the only component that writes the registers it models into it, from what the monitors see, so the debugger steps take the other fields of a register they write from a mirror that follows the design.
- `m_sys_cfg`, the settings and the memory of the subordinate agent on the host port.
  A byte of the memory that no write reached reads as a hash of its address.
- `m_dm_base_addr`, the address of the module in the memory map, and `m_rom_image`, the ROM image of the instance, which `tb.sv` hands over.
- `m_bus_bytes`, the width of the data buses in bytes, which the environment reads from the buses.
- `m_min_checks`, the number of checks of each kind that the scoreboard must make before the test can pass, which the test sets so that a run cannot pass without checks.
- `is_active`, which sets whether the environment is active or passive, and with it the mode of the JTAG agent.
  The AXI agents take their mode from their interface.
- `en_cov`, set by `+en_cov=1`, which the DVSim `cov` mode passes.

The knobs of the stimulus are not part of the environment configuration.
They sit in `riscv_debug_module_seq_cfg`, which the test creates and hands to the sequence it runs.

### Agents and models

The JTAG agent is active and drives TCK, TMS, TDI and `trst_n` as a debugger does, and sees TDO only while the wrapper enables it.
Its monitor publishes every IR and DR scan, which the predictor takes for the DTM registers and the status of the DMI operations.
`jtag_dmi_monitor` takes the same scans and publishes each DMI access when the DTM accepts its request and again with its response.
`sba_access_monitor` takes the DMI accesses and publishes each system bus access that the writes and reads of `sbcs`, `sbaddress0` and `sbdata0` imply, with the data read back, once the debugger has read `sbcs` idle.
It keeps the SBA registers of the DMI register model from the accesses it sees, for its own prediction of the next access: the address, the size and the data of each write it publishes come from the DMI writes it observed, and the data of each read from the DMI response of `sbdata0`, which the scoreboard checks against the host transaction when it pairs the access.
It checks the reads of `sbaddress0` against the address it keeps.
The extension keeps the configuration of each access at its trigger, so that a change of `sbautoincrement` before the data is taken does not move the check of its address, and returns its registers and its configuration to their reset values when `dmactive` is cleared.
The predictor keeps the other registers it models.

The AXI subordinate agent on the host port stands for the system bus.
It answers every system bus access from its memory, with the READY policy of its configuration and the latency, error and USER values that a response sequence picks for each transaction.

The AXI manager agent on the device port stands for the hart.
The hart steps send single reads and writes on it, at the debug memory base address plus the offsets of the [memory map].
Its idle channels stay unknown, as the AXI specification allows and as the agent does by default.
The request register of the device port adapter asserts every bit of a request known, the write data of a read included, so `tb.sv` turns that one assertion off and the wrapper issue records it.

The pins monitor samples the control and status pins at every clock edge and publishes each change, and the values at the first clock edge after reset, where the wrapper captures `debug_en_i`.

## Stimulus strategy

All stimulus goes through the three agents and the control pins.
There is no firmware at block level.

### Test sequences

All the sequences live in `seq_lib/`, next to `env/` and `tests/`, in the package `riscv_debug_module_seq_pkg`.
That package depends on the environment and not the other way round, so a top-level testbench that only reuses the passive environment compiles no sequence.
Each test is a class in `tests/`, derived from `riscv_debug_module_base_test`, which stops with a fatal error if a test entry runs it on its own.
Each test creates its virtual sequence and gives it its handles into the environment with `init_vseq()`, so the environment has no virtual sequencer.
`riscv_debug_module_base_test` also installs `dv_report_server`, which DVSim reads for the verdict, and sets a 10 ms watchdog that `+test_timeout_ns` overrides.

The sequences come in layers, from the lowest:

- **Debugger steps**: one sequence per operation of a debugger, each on `riscv_debug_module_debugger_base_seq`, which holds the debugger of the session: read the DTM registers, set `dmactive` and read the status registers, acknowledge the reset of the hart, request a halt and wait for the hart halted, request a resume and wait for the hart resumed, make a system bus access, request an ndmreset and wait for the hart reset, and the abstract command and program buffer operations.
  Each one calls the tasks of `jtag_rv_debugger` on the DMI register model, which carry the accesses through the JTAG agent, and reads the registers a debugger reads at that point.
- **Hart steps**: one sequence per operation of the hart on the device port, following the debug ROM: read the halt entry of the ROM, write HALTED, poll the flags until a resume or a go, write RESUMING, write GOING, read WHERETO, the command words and the data registers, and write EXCEPTION.
  Each step is a single read or write on the manager agent of the device port.
- **System steps**: `riscv_debug_module_ndmreset_ack_seq` acknowledges one reset request on `ndmreset_ack_i`, and `riscv_debug_module_base_vseq` drives `debug_en_i` and the DFT inputs before reset.
- **Scenarios**: `riscv_debug_module_main_vseq` runs a debug session: the debugger and the hart threads at once, each a loop of steps, so that they meet only through the debug module.
  The debugger halts and resumes the hart, runs abstract commands, accesses the system bus and requests ndmresets, in the mix and the order that the knobs give, and the hart answers each request as the debug ROM does.
  It starts a response sequence on the host port for the whole run.
  It stops cleanly at a reset and starts again after it.
- **Test sequences**: a directed scenario that one test runs, such as a CSR test, is a sequence too, so that a reset can stop it.

Apart from the CSR sequences, which compare what they read with the register models, the fields of `dmstatus` that follow the hart excepted, no sequence checks the debug module behaviour: the scoreboard does.
The debugger steps poll `dmstatus` and `sbcs` to know when to continue, as the specification tells a debugger to, and the scoreboard checks the values they read.

`riscv_debug_module_seq_cfg` holds the knobs of a run: the number of halt and resume rounds, of abstract commands, of system bus accesses and of ndmresets, the access sizes and the address range of the system bus accesses, the shares of reads, of read triggers and of autoincrement, the delays of the hart between a request and its answer, the delays of the system before an acknowledgement, and the latency of the system bus.
`riscv_debug_module_main_test` creates it through the factory, randomizes it once and hands it to `riscv_debug_module_main_vseq`.

`riscv_debug_module_main_test` runs `riscv_debug_module_main_vseq` with `riscv_debug_module_seq_cfg` as it is.
Each other functional test of the [testplan], apart from the CSR and stress tests, derives from it with a class that overrides `riscv_debug_module_seq_cfg`.
That class narrows some knobs to reach a corner more often.

### Test list strategy

The [testplan] is the authority for the list of tests and their description.

Randomized:

- The knobs of a run, then the order and the number of the rounds from them.
- The size, address and data of each system bus access, its read triggers and autoincrement, and the last round sits above the first lane of its bus word when no round before it did, so that the lanes of an address carry one access.
- The register, the command and the data of each abstract command.
- When the hart answers a request, when the system acknowledges a reset, and the READY and response delays of the system bus.
- The clock cycle at which each reset hits.

Directed:

- The CSR tests, apart from their register order and values.
- The debug disabled test, which holds `debug_en_i` low.

Stage split:

- V1 covers the nominal path through every port: `riscv_debug_module_smoke`, with the scoreboard and the assertions on.
- V2 covers every other testpoint, among them the CSR suites, the error scenarios, the debug disabled test, `riscv_debug_module_stress_all` and the reset test.

## Coverage

The [vPlan][vplan section] is the authority for the coverage expected.
Each vPlan feature links to its evidence: a covergroup, a code coverage metric, an assertion, or a test result.
DVSim merges the coverage of a regression and DVPlan back-annotates the results onto the vPlan.

### Functional coverage

`riscv_debug_module_env_cov` holds the covergroups.
It samples them from what the predictor publishes: each system bus access with its size and direction, and each DMI access with its register and operation.
Neither the sequences nor the scoreboard sample coverage, so the coverage measures what the debug module saw, and it works the same in passive mode.
The vPlan maps each covergroup to the features it covers.

### Code coverage

DVSim collects code coverage with `--cov`, and the `nightly` regression enables it.
The default Xcelium configuration selects `riscv_debug_module` and every module below it, with toggle coverage on the ports of `riscv_debug_module` only.

Exclusions sit in `cov/`, listed in `riscv_debug_module_sim_cfg.hjson`, and each one carries a written justification and is reviewed.
They cover what the instance cannot reach, such as the inputs tied off in the wrapper.

## Self-checking strategy

Four mechanisms check the design:

1. The scoreboard compares every DTM and DMI read, every debug memory access, every system bus access and the control and status pins with what the predictor expects.
2. The register models check register values in the CSR tests, through `mirror()` with `UVM_CHECK`.
3. Assertions check the AXI protocol on both ports, known values on every output, and the outputs held inactive while debug is disabled.
4. End-of-test checks catch accesses left unanswered and tests that checked too little.

### Predictor

`riscv_debug_module_predictor` is the reference model of the debug module, kept apart from the comparisons.
It receives the traffic of every port through analysis implementation ports (`uvm_analysis_imp`) connected to the monitors: each DTM scan, each DMI request and its completion, each system bus access that `sba_access_monitor` infers, each request and each completed transaction of the hart on the device port, and each change of the pins.
It never takes anything from a sequence or a driver.

`riscv_debug_module_dm_state` holds the state of the design, from the specifications:

- `dmactive`, the halt request, the resume request and `ndmreset` of `dmcontrol`, and `hartsel`.
- Whether the hart is halted, whether it acknowledged a resume, and whether it has been reset since the last `ackhavereset`.
- Whether a resume or a go is pending for the hart, which its flags byte reports, and the CHERI mode flag the hart last wrote.
- Whether an ndmreset request waits for its acknowledgement.
- The command in progress and `cmderr`.
  The abstract data, program buffer and `abstractauto` registers live in the DMI register model, which the predictor mirrors from the DMI writes.

The effects it applies, in the order the monitors report them:

- A DMI write of `dmcontrol` sets `dmactive`, `ndmreset`, the halt request and `hartsel`, requests a resume when the hart is halted and no halt request is set, and clears `havereset` on `ackhavereset`.
  While `dmactive` is 0, every other register and the hart state hold their reset values and writes to them are ignored.
- A DMI write of a data, program buffer or `abstractauto` register updates it, and a write of `command` starts the command, both only while no command runs.
- A write of HALTED through the device port marks the hart halted, a write of RESUMING marks it running and acknowledges the resume, a write of GOING marks the command started, a write of EXCEPTION ends it with the exception error, and writes of INTMODE and CAPMODE set the mode flag.
- A write of a data register through the device port updates it.
- An ndmreset request marks the reset pending, marks the hart running, as the debug spec 1.0 allows (3.2), drops its resume and ends any command.
  The acknowledgement, taken while the reset is pending and the request is low, sets `havereset`.
- A reset of the wrapper returns everything to its reset state, with `havereset` set, and drops every access in flight.

A DMI write takes effect when the DTM accepts the request, and the model keeps the state from before it until the DTM returns the response.
A read that completes in between may see either state, so its expectation carries one value per state, and the scoreboard accepts a read that matches one of them in full.
The same holds for the writes of the hart while a DMI read is in flight: the hart writes take effect in the model when the device port answers them, a few clocks after the module applied them, and a DMI read in flight accepts both states.
Once a read shows the state after a write, the state before it is no longer possible.

From these, it predicts:

- The response of every DMI access, and the value of every DMI read: `dmcontrol` with its write-only fields other than `resumereq` and its reserved bits at 0, `dmstatus`, `hartinfo`, `abstractcs`, `haltsum0`, the data and program buffer registers, `abstractauto`, and 0 for every register the PULP module does not implement.
- The value of every DTM read: IDCODE from the JTAG identifier of the chip, and `dtmcs` with the version, the address width the agent shifts, and the status of the last DMI operation, which a scan of `dtmcs` that writes `dmireset` clears.
- The response of every debug memory access, and the data of each read: the ROM image for the ROM, the flags byte of the hart, the data registers, the program buffer, the command words, and the jump that WHERETO holds for the command in progress.
- One transaction on the host port for each system bus access: its direction, address and AXI size, the bytes of the access on the lanes of its address, the strobes of a write and the data of a read, the `sberror` that the bus response gives, and when it may take place: after the DMI request that triggered it and before the DTM returned the first read of `sbcs` that showed the block idle after that request, which bounds a read before the debugger reads `sbdata0`.
- The writable fields of `sbcs` as the debugger left them, and no error while the bus answers OKAY.
- `sbaddress0` as last written, and `sbdata0` as last written or filled by a bus read, on the bytes of that read, when no bus read is pending.
- The value of `debug_req_o`, the halt request of an active module, of `ndmreset_req_o`, the `ndmreset` bit, and of `debug_en_o`, the enable captured at the first clock after reset.

The data that the DUT returns never enters the model, since the check of that response would then compare the DUT with itself, with one exception: the bytes of a bus read, which the scoreboard checks against the bus when it pairs the access, then fill `sbdata` for the reads of `sbdata0` that follow.
The predictor applies the rules of [Specification gaps][spec gaps] wherever the specifications leave a result open, for example the reset value of the mode flag.

### Scoreboard

`riscv_debug_module_scoreboard` extends `uvm_scoreboard` and takes what `riscv_debug_module_predictor` publishes: each access with its expected response and data, each system bus access with its expected transaction, and the expected pins.
From the AXI monitors it takes the requests and the completed transactions of the host port, which it pairs with the system bus accesses, and the requests of the device port, which it counts.
It compares the response and the data of each DTM, DMI and debug memory access with the prediction.
It pairs each system bus access with the next transaction on the host port, since the port carries nothing else, and compares them.
A system bus access that reaches the port with no inferred access, or the reverse, is an error.
It samples the pins through the pins monitor and compares them with the expected values at every change and at the completion of each DMI write of `dmcontrol`.
Between the request and the completion of such a write, a pin may still hold its value from before the change, and no other value.
At the first clock after reset, where the wrapper captures `debug_en_i`, the status pins still hold their reset values, and `debug_en_o` takes the captured value from the next clock.
The pins monitor publishes the sample of that next clock whether or not the pins changed, and the scoreboard requires the captured value on it.
An unknown value on a status pin is an error.
`en_scb` turns the comparisons off, while the predictor keeps running, so that the register models stay in step for the sequences that read them.

### Assertions

- The wrapper carries the `*Disable_A` assertions, which hold every output and every masked input at its inactive value while debug is disabled, and the vendored `dm_top` the known-value assertions on its outputs.
  `riscv_debug_module_fpv` proves the former, and both fire in simulation.
- `axi_sub_protocol_sva_if` checks the subordinate obligations of the AMBA AXI specification, issue H.c, on the device port, and `axi_mgr_protocol_sva_if` the manager obligations on the host port.
  Their knownness checks are the X checks on the AXI outputs of the DUT, except the sideband fields.
- The same interfaces check the other role on each port, so a fault in an agent fails as well.
- `tb.sv` turns off the `DataKnown_A` assertion of the fall-through register of the device port adapter, which asserts the write data of a read known while the AXI specification leaves it open: the only assertion of the DUT that does not run.
- `tb.sv` checks that the sideband fields of the AXI requests of the host port and of the responses of the device port are known with their VALID, that the TDO enable is known on every rising edge of TCK and TDO known while it is enabled, and that the DUT drives TDO while the TAP shifts with debug enabled.

All of them run in every test.

### End-of-test checks

At the end of the test the scoreboard reports:

- A DMI request or a system bus access left without its completion, a request accepted on either AXI port that never completed, and a W beat with no AW, which the AXI monitor reports.
- A transaction on the host port that matches no system bus access.
- A test that made fewer effective checks of a kind than its configuration asks for: the reads of each DTM register, the DMI reads of `dmcontrol`, `hartinfo` and `abstractcs`, the reads of `sbcs` with its presets, idle before an access and done after one, the reads of `dmstatus` in each of its states (while an ndmreset waits for its acknowledgement, with the hart reset, right after the acknowledgement, and otherwise), the DMI writes, the reads of the halt and resume entries of the debug ROM and of the flags, the HALTED and RESUMING writes, the system bus reads and writes, and the rising edges of the request pins that the model confirmed.
  A comparison that was turned off, or a read with nothing to compare, counts for nothing.

The vendored monitors also hold the end of the test for the watchdog delay of their base class, whether or not an access is in flight, and until a DMI or a system bus access in flight completes.

## Reuse at top level

The environment is built to run passive inside a top-level testbench:

- One passive `riscv_debug_module_env` brings the predictor, the scoreboard and the coverage into the top.
  Its JTAG agent keeps its monitor, which samples the TAP pins through a `jtag_mon_if` on the TCK of the top, since a `jtag_if` that nothing drives has no clock of its own.
  The agent still takes a `jtag_if`, with `is_active` pulled low and `trst_n` connected to the TAP reset, which the monitor reads for its reset.
  `is_active` of the environment configuration is set before `initialize()`, which passes it to the JTAG agent.
  Its AXI agents keep their monitors on an `axi_vip_if` in `Monitor` mode on each port, and the pins monitor observes the wrapper pins through a `pins_if` and the clock and reset of the wrapper through a `clk_rst_if`, so nothing drives the debug module.
- The top-level testbench instantiates those interfaces, each in the configuration scope of its own agent, and hands the environment the debug memory base address and the ROM image of its debug module.
  It compiles the assertion cores of this testbench and elaborates each bind once, through its simulation tops or its configuration, owns the report server and sets `en_cov`.
- In passive mode no component of this environment raises an objection, apart from the vendored monitors, which hold the end of the test for the watchdog delay of their base class and until a DMI or a system bus access in flight completes, and the scoreboard drops the minimum counts, which only a block test plans, and keeps its other end-of-test checks: a top-level test ends with the debug module idle.
- The vendored monitors set two conditions on the debugger of the top: it polls `sbcs` until idle after each bus access it triggers, the last one included, and reads `sbdata0` after each bus read, as `jtag_rv_debugger` does, since `sba_access_monitor` holds the access until those reads, and it resets the TAP through `trst_n`, since the monitors report a reset by TMS to nobody and the predictor would keep the instruction selected before it.
  The top also gives the two register models of the passive environment names of their own before they are locked, since UVM refuses two root models of one name (`UVM/REG/DUPLROOT`) and the vendored agent names them `jtag_dtm_ral` and `jtag_dmi_ral`.
- The debugger steps run at top level on the JTAG agent of the top, with a DMI register model built on that agent, since the frontdoors of a model carry its accesses through the agent it was built on.
  The model of the passive environment only mirrors what the monitors see, and the hart is the core of the top.
  The hart steps, the system steps and the resets in the middle of a session stay at block level.

## Tools

| Tool | Role | Version |
| :---- | :---- | :---- |
| Xcelium | Simulator | Pinned in [`tool_data.json`][tool_data.json] |
| DVSim | Build, run, regressions and coverage reports | Pinned in [`uv.lock`][uv.lock] |
| DVPlan | vPlan authoring and back-annotation of results | |

## Building and running tests

Simulations are built and run with [DVSim], from the simulation configuration `riscv_debug_module_sim_cfg.hjson`.
DVSim is in the nix shell of the repository, which finds Xcelium through the site EDA configuration that `$LOWRISC_EDA_CONFIG` names.
`nix develop` opens it, and this runs a single command in it from the repository root:

```console
nix run .#baremetal -- <command>
```

Run the smoke test:

```console
dvsim hw/ip/riscv_debug_module/dv/riscv_debug_module_sim_cfg.hjson -i riscv_debug_module_smoke
```

Run all the tests, or all of them with coverage:

```console
dvsim hw/ip/riscv_debug_module/dv/riscv_debug_module_sim_cfg.hjson -i all
dvsim hw/ip/riscv_debug_module/dv/riscv_debug_module_sim_cfg.hjson -i nightly
```

### Regressions

- `smoke`: `riscv_debug_module_smoke`.
- `all`: every test, each on the `reseed` count `riscv_debug_module_sim_cfg.hjson` gives it.
- `all_once`: every test once.
- `nightly`: the runs of `all`, with coverage.

The nightly regression of the project runs every test.

## File tree

```
hw/ip/riscv_debug_module/
  data/                               Testplan and vPlan.
  dv/
    riscv_debug_module_sim_cfg.hjson  DVSim simulation configuration.
    riscv_debug_module_sim.core       FuseSoC core for the sim target.
    doc/                              Block diagram.
    cov/                              Code coverage exclusions, each with its justification.
    tb/                               Testbench top: DUT, clock and reset, interfaces, reference ROM.
    tests/                            Test classes and their knob classes.
    env/                              Environment, configuration, pins monitor, predictor and its
                                      model, scoreboard, coverage and system memory.
    seq_lib/                          Sequences of every layer, in riscv_debug_module_seq_pkg.
```

## Testplan

The [testplan] holds the simulation testpoints and the stage of each.
A testpoint lists its tests once they exist in `riscv_debug_module_sim_cfg.hjson`.

## Verification plan

The vPlan, `data/riscv_debug_module_vplan.hjson`, holds the features to verify, grouped by where each is measured, with the requirement each one traces to.
Each feature links to its evidence: functional coverage, code coverage, assertions, test results, or a manual review where nothing can be measured.
It also gives the stage of each feature.

[testplan section]: #testplan
[vplan section]: #verification-plan
[assertions section]: #assertions
[spec gaps]: #specification-gaps
[component table]: #verification-components
[debug module page]: ../../../../doc/proj/debug_module.md
[verification stages]: ../../../../doc/proj/stages.md#hardware-ip-block-verification-stages
[debug spec]: https://github.com/riscv/riscv-debug-spec/raw/4e0bb0fc2d843473db2356623792c6b7603b94d4/riscv-debug-release.pdf
[block doc]: ../../../vendor/pulp_riscv_dbg/doc/debug-system.md
[memory map]: ../../../vendor/pulp_riscv_dbg/doc/debug-system.md#debug-memory-map
[arch doc]: ../../../../doc/ref/arch.md
[#980]: https://github.com/lowRISC/mocha/issues/980
[testplan]: ../data/riscv_debug_module_testplan.hjson
[tb diagram]: doc/tb.svg
[jtag agent]: ../../../vendor/lowrisc_ip/dv/sv/jtag_agent/README.md
[jtag dmi agent]: ../../../vendor/lowrisc_ip/dv/sv/jtag_dmi_agent/README.md
[axi agent]: ../../dv/axi_agent/README.md
[common_ifs]: ../../../vendor/lowrisc_ip/dv/sv/common_ifs/README.md
[dv_utils]: ../../../vendor/lowrisc_ip/dv/sv/dv_utils/README.md
[tool_data.json]: ../../../../tool_data.json
[uv.lock]: ../../../../uv.lock
[dvsim]: https://github.com/lowRISC/dvsim
