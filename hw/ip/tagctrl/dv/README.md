<!--
Copyright lowRISC and contributors (COSMIC project).
Licensed under the Apache License, Version 2.0, see LICENSE for details.
SPDX-License-Identifier: Apache-2.0
-->

# Tag controller DV document

This document is the block-level verification strategy for the Mocha tag controller.
It describes the testbench architecture, the origin of each component, the stimulus, the coverage model and the checking, and how to run the tests.
The [testplan][testplan section] holds the testpoints, so they are not restated here.

## Goals

- Verify `axi_tagctrl_top` at block level, through dynamic simulation with a UVM testbench.
- Run the tests of the [testplan][testplan section] towards closing code and functional coverage on the block and its sub-modules.
- Verify the HPDCache instances of the tag lookup engine through the ports of `axi_tagctrl_top`, since they have no DV environment of their own; their code coverage counts towards the targets of the block.
- Take every expected result from the specification, and report each place where the specification is silent or the RTL disagrees with it.

No formal testbench is planned.

## Current status

This document is the specification of the complete DV environment, not a record of its current state.
Parts of it are not in the tree yet.
The stage reached and its checklist are recorded under [Verification sign-offs][sign-offs] on the Mocha tag controller page.
The stages and their checklists are defined in [stages.md][verification stages].

## Design features

The block is the Capabilities Limited tag controller, vendored in `hw/vendor/tagctrl`.
Its [specification] is authoritative.
What follows is the subset that shapes this testbench.

- A tagged AXI subordinate carries a capability tag in the user field of each beat.
  Requests to the covered region are forwarded to the untagged AXI manager without user fields, and their tags are kept in a tag table in the memory behind that manager.
  Requests outside the covered region are forwarded with their tags dropped.
- A configuration AXI subordinate holds the register map in its first 4 KiB, with 64-bit registers.
  `covered_base`, `covered_top` and `tag_table_base` set the covered region and the tag table, `tag_table_top` reads back the end of the tag table, `control` takes the start, resume, stop and lock commands, and `status` shows the state, the lock and an error code.
- A state machine with the states Unconfigured, Zeroing, Serving and Flushing.
  A start takes the region registers, zeroes the root of the tag table, and serves with every tag clear.
- Tags are kept per 16-byte chunk, so a capability is 128 bits.
- One clock and one asynchronous active-low reset, and `test_i` is tied to 0.

The testbench builds the block in two configurations, which `tagctrl_env_pkg` defines.
The baseline:

- 64-bit data and addresses, a 1-bit user field and 6-bit IDs on the subordinates.
- `init_start`, `init_locked`, `allow_resume` and `allow_flush_when_locked` clear, so the controller leaves reset Unconfigured and is configured through the configuration subordinate.
- No performance counters.
- Every other parameter at its default.

The Mocha configuration, the `mocha_cfg` build mode, which defines `TAGCTRL_MOCHA_CFG`:

- The parameters `top_chip_system` instantiates the block with, taken from `top_pkg`: the widths of the primary crossbar's device side, with 5-bit IDs, and the capability size.
- `init_start` and `init_locked` set, with the `init_*` region covering the usable DRAM and the tag table in the carve-out above it, so the controller zeroes and serves from reset and is locked.
- The configuration subordinate stays connected, so a test can still read `status`.

The register logic is hand-written in the RTL.
[`tagctrl.hjson`][tagctrl.hjson] describes the registers from the specification and only generates the register model.

## Specification gaps

Where the specification leaves a result open, the predictor accepts every outcome it allows, or stops the test as not modelled.
The environment assumes:

- A configuration access is a single 64-bit beat, and a write updates only the bytes its strobes enable ([upstream #44]).
- A chunk's tag on a read is set if the user field of any beat carrying its bytes is set, and is only required set when the chunk is read whole ([upstream #86]).
- Whether `tag_table_top` reflects an error in the region registers before a start is left unchecked.

The specification contradicts itself in four places:

- The register table and the register sections give `perf_inhibit` and `perf_select` different offsets ([upstream #83]).
  The performance registers are left out of the register model, and the read walk covers every offset of the register map, both sets included.
- The region registers ask for an 8 KiB aligned covered region, and the `covered_align` parameter defaults to 4 KiB.
  The controller is only started with an 8 KiB aligned region, which no reading puts in error.
- A stop ends Unconfigured in the state machine section and Serving in the `control` register section.
  Stop is not driven before V2.
- `tag_table_top` bounds the tag table at 1/127 of the covered region or 128 bytes, and the table layout exceeds it for regions from 12 KiB to about 2.5 MiB ([upstream #85]).
  The controller is only started with a 4 MiB region.

Upstream settles the second and third in [`56dc176`][upstream 56dc176], on `covered_align` and on Unconfigured.
The re-vendor that brings this in is [lowRISC/mocha#995][mocha 995].

## Out of scope

- The integration of the block in Mocha: the crossbar in front of its ports and the memory map.
  The Mocha build checks the block with the parameters `top_chip_system` gives it, not its connections.
- The sub-modules on their own, including the HPDCache instances of the tag lookup engine.
  They are verified here through the ports of `axi_tagctrl_top`.

## Testbench architecture

The environment is plain UVM.
It drives the subordinates with the [AXI agent] and builds everything else on `uvm_pkg` classes.
The register model still comes from [`ralgen`][ralgen], whose `dv_base_reg` classes extend `uvm_reg`.

### Verification components

The components come from four sources:

- **Reuse**: taken as it is.
- **Reuse and extend**: a shared component, extended for every environment that uses it.
- **Build**: written for this environment, or for Mocha DV when the location is shared.
- **Generated**: produced at build time from a description in this tree.

| Component | Origin | Location |
| :---- | :---- | :---- |
| `tagctrl_base_test`, and one test class and knob class per test | Build | `tests/` |
| `tagctrl_env`, `tagctrl_env_cfg` and `tagctrl_virtual_sequencer` | Build | `env/` |
| `tagctrl_scoreboard`, with `tagctrl_predictor` and its expectations, `tagctrl_exp` and a subclass per port | Build | `env/` |
| `tagctrl_env_cov`, the functional coverage model | Build | `env/` |
| Sequences and the knob class `tagctrl_seq_cfg`, in `tagctrl_seq_pkg` | Build | `seq_lib/` |
| `axi_mgr_agent`, one per subordinate | Reuse and extend | [`hw/ip/dv/axi_agent`][axi agent] |
| `axi_agent`, observing the untagged manager | Reuse and extend | [`hw/ip/dv/axi_agent`][axi agent] |
| `axi_mgr_protocol_sva_if` and `axi_sub_protocol_sva_if`, bound to every `axi_if` | Reuse and extend | `hw/ip/dv/axi_agent/sva` |
| `axi_vip_if`, one per port | Reuse | `hw/ip/dv/axi_agent/axi_vip` |
| `axi_sim_mem`, the memory behind the untagged manager | Reuse | [`hw/vendor/pulp_axi`][axi_sim_mem] |
| `clk_rst_if` | Reuse | [`common_ifs`][common_ifs] |
| `top_pkg`, the parameters of the Mocha build | Reuse | `hw/top_chip/rtl` |
| `dv_test_status_pkg` | Reuse | `dv_utils` |
| Register model, `tagctrl_ral_pkg` | Generated | `ralgen` from [`tagctrl.hjson`][tagctrl.hjson] |

### Top level testbench

`tb/tb.sv` instantiates:

- `clk_rst_if`, the single clock and reset at 100 MHz, published in `uvm_config_db` as `clk_rst_vif`.
- The DUT `axi_tagctrl_top` as `dut`, with the parameters and widths of `tagctrl_env_pkg` for the build.
- One `axi_vip_if` in `Manager` mode on each of the configuration and tagged subordinates.
  Each publishes its `axi_if` for the agent of that port, `env.m_cfg_agent` or `env.m_tag_agent`.
- `axi_sim_mem` on the untagged manager, with random data where nothing was written.
  It leaves the byte lanes a read beat does not use at X, and `tb.sv` reads them as 0.
- One `axi_vip_if` in `Monitor` mode on the untagged manager, publishing its `axi_if` for `env.m_mem_agent`.

The agent's `sva` core binds the protocol checkers into every `axi_if`, so all three ports are checked with no bind file in this tree.

### Environment configuration

The test creates `tagctrl_env_cfg`, fills it, and hands it to the environment before `build_phase`.
It holds:

- `clk_rst_vif`, from `uvm_config_db`.
- `ral`, the register block at offset 0 of the configuration subordinate, built and locked by `initialize()`.
- `en_cov`, set by `+en_cov=1`, which the DVSim `cov` mode passes, builds and samples the coverage model.
- `check_zeroing_seen` and `min_set_tags_checked`, the end-of-test checks a test asks for.
- The `init_*` parameters of the build, which the predictor starts from on reset.

### AXI agents

Each subordinate has one [`axi_mgr_agent`][axi agent], and an `axi_agent` observes the untagged manager.
`tagctrl_env` runs `run_layered_register_vseq()` on the configuration agent, so the default map of the register block sends its accesses through that agent's register layering sequencer and `axi_reg_adapter`.
Each agent's monitor feeds the scoreboard, and the reset monitor of the tagged agent gives it the reset.
`tagctrl_virtual_sequencer` holds the transfer sequencer of each agent, the register block and the clock and reset.

### UVM RAL model

`ralgen` generates `tagctrl_ral_pkg` from [`tagctrl.hjson`][tagctrl.hjson] at build time.
Auto-prediction is off and the mirror is never updated: the predictor holds the register state and the scoreboard checks every read.

### Global types and parameters

`tagctrl_env_pkg` holds what the testbench and the environment share: the widths, geometry and `init_*` parameters of the build, the register offsets as `tagctrl_reg_e`, the `status` fields and `control` commands, and `tagctrl_port_e`, which names the two subordinates.

## Stimulus strategy

All stimulus goes through the two AXI agents, as register accesses through the register model or as transfers on the agent's sequencer.
There is no firmware at block level.
The stimulus runs one access at a time: each access completes before the next one starts.

### Test sequences

The sequences live in `seq_lib/`, next to `env/` and `tests/`, in the package `tagctrl_seq_pkg`.
That package depends on the environment and not the other way round, so a testbench that only reuses the environment compiles no sequence.

The stimulus comes in layers:

- **Steps**: `tagctrl_reset_seq` resets the DUT, and `tagctrl_access_seq` sends one access and waits for its response.
  `tagctrl_cfg_program_seq` writes the region registers, `tagctrl_cfg_command_seq` writes a command to `control`, and `tagctrl_cfg_await_seq` polls `status` until Zeroing ends and reads `tag_table_top`, all three through the register model.
  `tagctrl_cfg_walk_seq` reads every register, the performance registers and the reserved space, or reads, writes and reads again each register.
- **Main sequence**: `tagctrl_main_vseq` resets, walks the register map, programs the region registers and starts, and waits for Serving, as its knobs ask.
  It then runs random accesses on both subordinates, with the read-backs its knobs ask for.

None of these sequences checks anything: the scoreboard does.
`tagctrl_seq_cfg` holds the knobs of a run: whether to configure and start, the region registers, the register walk, the number of accesses, the weights of the two subordinates, the scope and write share of configuration accesses, and the write share and read-back of tagged accesses.
`tagctrl_base_test` creates it through the factory, randomises it once and hands it to the sequence the test names in `test_seq_s`, `tagctrl_main_vseq` by default.
`+UVM_TEST_SEQ` may name that sequence too, but only the same one.
Each test is a class in `tests/` that overrides `tagctrl_seq_cfg` with a knob class narrowing the knobs to its testpoint, and sets the end-of-test checks it needs.
A new testpoint adds a knob class and a test, not a sequence.

The controller is only started with the baseline region layout: a 4 MiB covered region, 8 KiB aligned, with uncovered space below and above it and the tag table outside it.
In the Mocha build nothing configures it: the knobs take the `init_*` region, and tagged accesses either wait for Serving or start straight after reset.
Tagged accesses go to the covered region as INCR bursts of whole aligned 16-byte chunks at the full bus width, each chunk carrying one tag, and each burst within one 64-byte line.
Configuration accesses are single 64-bit beats.

### Test list strategy

The [testplan] is the authority for the list of tests.

Randomised:

- The region registers, within the baseline layout when the controller is started.
- The values, offsets and order of configuration accesses within the scope of the test.
- The addresses, lengths, data and tags of tagged accesses.
- The channel timing the agents apply.

Directed:

- The order of reset, register walk, configuration and start.
- The offsets of the register walk.

Stage split:

- V1 covers reset values, the register map, the region registers, the start, the tag round trip, and the configuration from the parameters: `tagctrl_reset_state`, `tagctrl_register_map`, `tagctrl_region_registers_readback`, `tagctrl_control_start` and `tagctrl_tag_roundtrip` on the baseline, and `tagctrl_tag_roundtrip_mocha_cfg` and `tagctrl_static_configuration` on the Mocha build.
- V2 covers every other testpoint: the stop, resume and lock commands, the errors, accesses to the tag table, the other burst shapes and bursts across 64-byte lines, concurrent accesses, and the performance counters, with functional and code coverage to the 90% goal of the stage.
- V3 closes coverage to 100% with reviewed exclusions, with every seed passing.

## Coverage

DVSim merges the coverage of a regression and reports it against the testplan.

### Functional coverage

`tagctrl_env_cov` holds the covergroups.
The scoreboard builds it when `en_cov` is set and samples it from each access that matched its expectation.

| Covergroup | What it samples | Testpoints |
| :---- | :---- | :---- |
| `cfg_access_cg` | Each configuration access: the register or other space, crossed with the direction | `tagctrl_reset_state`, `tagctrl_register_map` |
| `control_cg` | Each `control` write: the command bits, one-hot, none or several, crossed with whether the last `status` read showed Locked | `tagctrl_control_start` |
| `status_state_cg` | Each `status` read: the state and Locked | `tagctrl_control_start` |
| `tag_roundtrip_cg` | Each chunk read back whole after it was written while Serving: its tag, crossed with whether the read touched one chunk or several | `tagctrl_tag_roundtrip` |

The region register values read back are covered by the result of `tagctrl_region_registers_readback`.

### Code coverage

DVSim collects code coverage with `--cov`, and the `nightly` regression enables it.
The default Xcelium configuration selects `axi_tagctrl_top` and every module below it.
The targets are those of the stages: 90% of each metric at V2 and 100% at V3.

## Self-checking strategy

Three mechanisms check the design:

1. The scoreboard checks every access on both subordinates: its response, the data read and the tags read, and the request it is forwarded as on the untagged manager.
2. Assertions check the AXI protocol on all three ports and known values on the DUT outputs.
3. End-of-test checks catch tests that checked too little.

### Scoreboard

`tagctrl_scoreboard` extends `uvm_scoreboard` and holds no rule of the specification.
It takes every completed access on both subordinates in the order they complete, which with one access at a time is the order the DUT served them in.
For each access it asks `tagctrl_predictor` for an expectation, compares the access against it, then hands the access to the predictor.

`tagctrl_predictor` is the reference model, built from the specification.
Each rule it applies cites the lines of the specification it comes from, as `tag_controller.adoc:<line>`.
It holds:

- The region registers, the configuration taken by the last start, and the lock.
  On reset it takes the `init_*` parameters, so with `init_start` set it starts at once.
- The states a `status` read may show.
  Zeroing lasts as long as the design takes, so after a start a read may show Zeroing or Serving, and a read showing Serving settles it.
- The bytes written through the tagged subordinate, and the tag of each chunk written while Serving in the covered region.

An expectation, a `tagctrl_exp` subclass, holds the set of results the specification allows rather than one value:

- A configuration access answers OKAY.
  A read returns the predicted register value, or for `tag_table_top` a 64-byte aligned value from the end of the leaf table, `tag_table_base` plus 1/128 of the covered region, up to the most tag table space the covered region may need.
  A `status` read has its reserved bits clear, Locked as predicted, one state bit set from the allowed states, and no error before the region registers are first written.
- A tagged access answers OKAY.
  A read returns every byte written earlier through the tagged subordinate, and a clear tag for every chunk unless that chunk was last written with its tag set while Serving.
  Such a chunk read whole must return its tag set.
- A tagged access is forwarded to the untagged manager as the same request without user fields, writing the same bytes, and a read returns what the forwarded read fetched.
  The scoreboard pairs each tagged access, in order, with the next transaction on the untagged manager.
  The predictor counts a transaction as the controller's own when every byte of it lies in the tag table of the running configuration, and any other transaction left unpaired at the end of the test fails it.

A result outside the predictor's scope stops the test with a fatal error naming what is not modelled, so no test passes on a result the model cannot predict.
On reset the predictor and the coverage model return to their reset state.

### End-of-test checks

At the end of the test the scoreboard reports:

- A start after which no `status` read showed Zeroing, in a test that sets `check_zeroing_seen`.
- Fewer set tags checked than `min_set_tags_checked`.

`tagctrl_access_seq` fails the test at once if an access gets no response within 10000 clock cycles, or 200000 in a build that starts from reset, whose zeroing of the whole `init_*` region holds off the first tagged access.

### Assertions

- The RTL carries known-value assertions on the valid and ready signals of every port, with the payloads gated on their valid.
- `axi_sub_protocol_sva_if` checks the subordinate obligations of the AMBA AXI specification on the configuration and tagged subordinates.
- `axi_mgr_protocol_sva_if` checks the manager obligations on the untagged manager, and on the two subordinates, so a fault in the agent fails as well.
  On the untagged manager the DUT's ready may follow the memory's outputs, which `axi_sim_mem` applies 1 ns after the clock edge.
  The subordinate checks are off there, since the subordinate is the testbench memory.

All run in every test.

## Reuse at top level

In `top_chip_system` the tagged subordinate is driven from the CPU, the configuration subordinate is tied off, and the controller starts locked from its `init_*` parameters.
The environment can only be reused there passively:

- Every agent observes through an `axi_vip_if` in `Monitor` mode, and none drives.
- The predictor and the scoreboard keep checking the tagged subordinate and the untagged manager: the data and tags of tagged reads, the forwards, and the controller's own requests.
- The predictor takes the start, the region and the lock from the `init_*` parameters, as in the Mocha build.
- The register model, the virtual sequencer and the sequences are not built.

`tagctrl_env` stops with a fatal error unless both subordinate agents drive.
The passive path comes with the reuse at top level.

## Tools

Versions are pinned in [`tool_data.json`][tool_data.json] at the repository root.

| Tool | Role |
| :---- | :---- |
| Xcelium | Simulator |
| DVSim | Build, run, regressions and coverage reports |

## Building and running tests

Simulations are built and run with [DVSim], from the simulation configuration `tagctrl_sim_cfg.hjson`.
DVSim and the simulators are in the Mocha nix shell.
`nix develop` opens it, and this runs a single command in it from the repository root:

```console
nix run .#baremetal -- <command>
```

Run one test, or the smoke regression:

```console
dvsim hw/ip/tagctrl/dv/tagctrl_sim_cfg.hjson -i tagctrl_tag_roundtrip
dvsim hw/ip/tagctrl/dv/tagctrl_sim_cfg.hjson -i smoke
```

Run the V1 tests, or all the tests with coverage:

```console
dvsim hw/ip/tagctrl/dv/tagctrl_sim_cfg.hjson -i v1
dvsim hw/ip/tagctrl/dv/tagctrl_sim_cfg.hjson -i nightly
```

The Mocha batch configuration [`mocha_sim_cfgs.hjson`][mocha_sim_cfgs.hjson] includes the tag controller, so the same regressions run from it:

```console
dvsim hw/top_chip/dv/mocha_sim_cfgs.hjson --select-cfgs tagctrl -i smoke
```

### Regressions

- `smoke`: `tagctrl_reset_state` and `tagctrl_tag_roundtrip`.
- `v1`: the seven V1 tests, on both builds.
- `all`: every test, each on the `reseed` count `tagctrl_sim_cfg.hjson` gives it.
- `all_once`: every test once.
- `nightly`: the runs of `all`, with coverage.

## File tree

```
hw/ip/tagctrl/
  data/                       Register description and testplan.
  dv/
    tagctrl_sim_cfg.hjson     DVSim simulation configuration.
    tagctrl_sim.core          FuseSoC core for the sim target.
    tb/                       Testbench top: DUT, clock and reset, interfaces, memory.
    tests/                    Test classes and their knob classes.
    env/                      Environment, configuration, scoreboard, predictor and expectations, coverage.
    seq_lib/                  Sequences and the knob class, in tagctrl_seq_pkg.
```

## Testplan

The [testplan] holds the simulation testpoints and the stage of each.
A testpoint lists its tests once they exist in `tagctrl_sim_cfg.hjson`.

[testplan section]: #testplan
[sign-offs]: ../../../../doc/proj/tagctrl.md#verification-sign-offs
[verification stages]: ../../../../doc/proj/stages.md#hardware-ip-block-verification-stages
[specification]: ../../../vendor/tagctrl/docs/tag_controller.adoc
[tagctrl.hjson]: ../data/tagctrl.hjson
[axi agent]: ../../dv/axi_agent/README.md
[axi_sim_mem]: ../../../vendor/pulp_axi/src/axi_sim_mem.sv
[ralgen]: ../../../vendor/lowrisc_ip/dv/tools/ralgen/README.md
[common_ifs]: ../../../vendor/lowrisc_ip/dv/sv/common_ifs/README.md
[tool_data.json]: ../../../../tool_data.json
[dvsim]: https://github.com/lowRISC/dvsim
[mocha_sim_cfgs.hjson]: ../../../top_chip/dv/mocha_sim_cfgs.hjson
[testplan]: ../data/tagctrl_testplan.hjson
[upstream #44]: https://github.com/Capabilities-Limited/axi_cheri_tagcontroller/issues/44
[upstream #83]: https://github.com/Capabilities-Limited/axi_cheri_tagcontroller/issues/83
[upstream #85]: https://github.com/Capabilities-Limited/axi_cheri_tagcontroller/issues/85
[upstream #86]: https://github.com/Capabilities-Limited/axi_cheri_tagcontroller/issues/86
[upstream 56dc176]: https://github.com/Capabilities-Limited/axi_cheri_tagcontroller/commit/56dc176
[mocha 995]: https://github.com/lowRISC/mocha/issues/995
