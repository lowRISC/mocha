<!--
Copyright lowRISC and contributors (COSMIC project).
Licensed under the Apache License, Version 2.0, see LICENSE for details.
SPDX-License-Identifier: Apache-2.0
-->

# AXI to TL-UL converter DV document

This document is the block-level verification strategy for the AXI to TL-UL converter.
It describes the testbench architecture, the origin of each component, the stimulus, the coverage model and the checking, and how to run the tests.
The [testplan][testplan section] holds the testpoints and the [vPlan][vplan section] holds the features to verify with their coverage, so neither is restated here.

## Goals

- Verify the `axi_to_tlul` converter, which turns each burst that it supports on its 64-bit AXI4 subordinate port into TL-UL accesses on its 32-bit host port and answers the others with SLVERR, through dynamic simulation with a UVM testbench.
- Run the tests of the [testplan][testplan section] towards closing code and functional coverage on the converter and its sub-modules.

No formal testbench is planned.

## Current status

This document is the specification of the complete DV environment, not a record of its current state.
Parts of it are not in the tree yet.
The stages and their checklists are defined in [stages.md][verification stages].

## Design features

These documents describe the design, and this document does not restate them:

- The [converter specification][specification].
- AMBA AXI and ACE protocol specification, issue H.c: burst addressing (A3.4.1), write strobes (A3.4.4), responses (A3.4.5), memory types (A4.4), ordering (A4.8, A6.3), exclusive accesses (A7.2) and atomic transactions (E1.1).
- TL-UL, as the [OpenTitan TL-UL documentation][tlul] describes it, with the command and response integrity in `a_user` and `d_user`.

The expected results come from these documents only.
Where the RTL disagrees with them, the test fails and the disagreement is raised as an issue.

## Out of scope

- The integration of the converter in a top: the interconnect in front of its AXI port, the address map, and the devices behind its TL-UL port.
  The top-level testplans cover them.
- The sub-modules on their own: the PULP AXI data width converter, cut and AXI to memory adapter, and the TL-UL host adapter.
  They are verified here through the converter ports.

## Testbench architecture

The environment is plain UVM.
It drives the AXI port with the [AXI agent], answers the TL-UL port with the OpenTitan [TL-UL agent][tl_agent], and builds everything else on `uvm_pkg` classes.

### Block diagram

![AXI to TL-UL converter block-level testbench][tb diagram]

### Verification components

The components come from three sources:

- **Reuse**: taken as it is.
- **Reuse and extend**: a shared component, extended for every environment that uses it.
- **Build**: written for this environment.

The last column says which components a passive environment keeps, as when it runs inside a top-level testbench.

| Component | Origin | Location | Kept in passive mode |
| :---- | :---- | :---- | :---- |
| `axi_to_tlul_base_test`, the tests derived from it and their knob classes | Build | `tests/` | No |
| `axi_to_tlul_seq_cfg`, the stimulus knobs, randomized once per run | Build | `seq_lib/` | No |
| `axi_to_tlul_main_vseq` and `axi_to_tlul_burst_seq` | Build | `seq_lib/` | No |
| `axi_to_tlul_device_seq`, which extends `tl_device_seq` | Build | `seq_lib/` | No |
| `axi_to_tlul_env` and `axi_to_tlul_env_cfg` | Build | `env/` | Yes |
| `axi_to_tlul_predictor`, with its expectation `axi_to_tlul_exp_item` | Build | `env/` | Yes |
| `axi_to_tlul_scoreboard` | Build | `env/` | Yes |
| `axi_to_tlul_env_cov`, the functional coverage model | Build | `env/` | Yes |
| `axi_to_tlul_bind`, which binds `tlul_assert` to the TL-UL port | Build | `sva/` | Yes |
| `axi_mgr_agent`, whose monitor also publishes the first cycle each response and each R beat is presented, and which drives `AWATOP` | Reuse and extend | [`hw/ip/dv/axi_agent`][axi agent] | Monitor only |
| `axi_vip_if`, which carries `AWATOP` in every mode | Reuse and extend | `hw/ip/dv/axi_agent/axi_vip` | Yes |
| `axi_mgr_protocol_sva_if` and `axi_sub_protocol_sva_if`, bound to every `axi_if`, which also accept the request rules and the R beats of an atomic transaction (E1.1.3, E1.1.7) | Reuse and extend | `hw/ip/dv/axi_agent/sva` | Yes |
| `tl_agent` in device mode, and `tl_device_seq` | Reuse | [`tl_agent`][tl_agent] | Monitor only |
| `tlul_assert` | Reuse | [`hw/vendor/lowrisc_ip/ip/tlul`][tlul_assert] | Yes |
| `clk_rst_if` and `pins_if` | Reuse | [`common_ifs`][common_ifs] | Yes |
| `dv_report_server` and the `dv_utils` macros | Reuse | [`dv_utils`][dv_utils] | Macros only |

### Top level testbench

`tb.sv` instantiates:

- `clk_rst_if`, the single clock and reset.
- The DUT `axi_to_tlul` as `dut`, with the AXI widths and types of `top_pkg`, the package of the top that instantiates the converter, and a 32-bit TL-UL port.
- `u_axi_vip_if`, an `axi_vip_if` in manager mode on the AXI port, for the AXI manager agent.
- `tl_if` on the TL-UL port, for the TL-UL agent.
- `instr_type_if`, a `pins_if` that drives `instr_type_i`.

`axi_to_tlul_sim_cfg.hjson` also compiles the bind modules listed in `sim_tops`.
`axi_mgr_protocol_bind` and `axi_sub_protocol_bind` bind the AXI protocol assertions to every `axi_if`.
`axi_to_tlul_bind` binds `tlul_assert` to the TL-UL port of every `axi_to_tlul`, as the host there.

### Environment configuration

`axi_to_tlul_env_cfg` holds:

- The clock and reset interface, and the interface on `instr_type_i`.
- `m_tl_agent_cfg`, which makes the TL-UL agent a device and turns its own coverage off, since the coverage model samples the AXI bursts.
- `m_bus_bytes`, the width of the AXI data bus, which the environment reads from the bus.
- `m_num_bursts`, the exact number of bursts that the scoreboard must check, which the test sets so that a run cannot pass without checks.
- `is_active`, which sets whether the environment is active or passive, and with it the mode of both agents.
- `en_cov`, which `+en_cov=1` sets.

The knobs of the stimulus are not part of the environment configuration.
They sit in `axi_to_tlul_seq_cfg`, which the test creates and hands to the virtual sequence.

### Agents and models

The AXI manager agent is active.
It drives the five channels of the AXI port, the way an interconnect does in a system, and its monitor publishes every request, every response with the first cycle it was presented, and every completed burst.

The TL-UL agent is an active device, which stands for the TL-UL devices behind the host port.
`axi_to_tlul_base_vseq` starts `axi_to_tlul_device_seq` on it from the start of the virtual sequence to its end.
It answers every request in order, after random delays, with random read data and the TL-UL response integrity, and returns `d_error` on the share of accesses that the knobs ask for.
It answers any request, legal or not, so that `tlul_assert` and the scoreboard judge it rather than a randomization failure in the device.

## Stimulus strategy

### Test sequences

All the sequences live in `seq_lib/`, next to `env/` and `tests/`, in the package `axi_to_tlul_seq_pkg`.
That package depends on the environment and not the other way round, so a top-level testbench that only reuses the passive environment compiles no sequence.
The sequences come in layers, from the lowest:

- **Bursts**: `axi_to_tlul_burst_seq` sends one burst picked from the knobs of the run: a read or a write, FIXED, INCR or WRAP, of any size, length and memory type the knobs allow, many of them single-beat, with full or random strobes, exclusive writes included, on addresses that a 32-bit TL-UL address reaches.
  It also sends atomic transactions of each kind that E1.1.6 encodes, which the AXI manager agent drives on `AWATOP`.
- **Scenarios**: `axi_to_tlul_main_vseq` sets `instr_type_i` for the run and sends the bursts that the knobs ask for, with up to the number in flight that they allow.
  It stops cleanly at a reset and starts again after it.
  The reset test applies resets from the base virtual sequence at random times, between and during bursts.

No sequence checks the converter behaviour: the scoreboard does.

`axi_to_tlul_seq_cfg` holds the knobs of a run: the number of bursts and how many may be in flight, the shares of writes, of FIXED and WRAP bursts and of single-beat bursts, the longest INCR burst, the share of write beats with random strobes, the AxCACHE encodings, the share of TL-UL error responses, the READY and response delays on both ports, and `instr_type_i`.
`axi_to_tlul_main_test` creates it through the factory, randomizes it once and hands it to the main sequence.

Each test has its own class.
`axi_to_tlul_main_test` runs the main sequence with `axi_to_tlul_seq_cfg` as it is.
The other tests narrow the knobs with a derived class of `axi_to_tlul_seq_cfg`, which the factory puts in place of the base class.

### Test list strategy

The [testplan] is the authority for the list of tests.

Randomized:

- The knobs of a run, then each burst from them: direction, burst type, size, length, address, memory type, strobes and exclusive accesses.
- `instr_type_i`, once per run.
- The number of bursts in flight and the READY and response delays on both ports.
- The read data and the error responses of the TL-UL device.
- When a reset hits the traffic.

Directed:

- Nothing at block level.
  The tests reach their corners, such as an error on either word of a beat or an exclusive write with no strobe set, by narrowing the knobs.

Stage split:

- V1 covers the nominal path: `axi_to_tlul_smoke`, with the scoreboard and the assertions on.
- V2 covers every other testpoint.

## Coverage

The [vPlan][vplan section] is the authority for the coverage expected.
Each vPlan feature links to its evidence: a covergroup, a code coverage metric, an assertion, or a test result.

### Functional coverage

`axi_to_tlul_env_cov` is built when `+en_cov=1` is set, which the DVSim coverage mode does.
It samples the bursts completed on the AXI port from the AXI monitor, so it works the same in passive mode.
The vPlan maps each covergroup to the features it covers.

### Code coverage

DVSim collects code coverage with `--cov`, and the `nightly` regression enables it.
Exclusions sit in `cov/`, listed in `axi_to_tlul_sim_cfg.hjson`, and each one carries a written justification and is reviewed.

## Self-checking strategy

Three mechanisms check the design:

1. The scoreboard compares the TL-UL accesses made for each burst with the accesses that the predictor expects, and the responses and read data of the burst with those it derives from the TL-UL responses.
2. Assertions check the AXI and TL-UL protocols on the two ports and known values on the AXI outputs.
3. End-of-test checks catch accesses left unanswered and tests that checked too little.

### Predictor

`axi_to_tlul_predictor` is the reference model of the converter, kept apart from the comparisons.
It takes each burst from the AXI monitor, never from a sequence or a driver, and publishes the TL-UL accesses that the converter specification gives it:

- Each beat carries the bytes that the burst equations of A3.4.1 give it.
- Each 32-bit word that holds bytes of the beat takes one TL-UL access with `a_size` 2 at the address of the word, in the order of the bytes in the burst.
- A read beat reads the word with a `Get` and a full mask.
  A write beat writes the bytes whose `WSTRB` bit is set, with their data, as a `PutFullData` when all four bytes of the word are written and a `PutPartialData` otherwise.
  A word of the beat with no strobe set may take a `PutPartialData` with an empty mask, or no access.
- Every access carries `instr_type_i` in `a_user`, with the command and data integrity of TL-UL.
- A WRAP burst, a FIXED burst of more than one beat and an atomic transaction take no access.

### Scoreboard

`axi_to_tlul_scoreboard` takes the requests and the responses of the AXI port from the AXI monitor, and the requests and the responses of the TL-UL port from the TL-UL monitor.
It expects the accesses of each burst from its AXI request on, and matches each TL-UL access to an expected access of a burst in flight.
Within a burst, it expects the accesses in the order of the beats, and the accesses of a beat in address order, as the converter specification gives them.
Among the accesses of one ID, it keeps the Device reads in burst order, the Device writes in burst order (A4.8, A6.5.1), and the writes to overlapping bytes in burst order (A6.5.1).
It accepts any other order between bursts.
An access that matches no expected access fails, and so does an access requested before the handshake of the AXI request of its burst, since the converter never accesses a word that holds no byte of the transaction.
It checks each access against its expectation: address, size, opcode, mask, write data, `instr_type` and integrity.

It derives the expected responses of each burst from the TL-UL responses of its accesses:

- A WRAP burst, and a FIXED burst of more than one beat, get SLVERR.
- An atomic transaction gets SLVERR, on its write response and on the read data that AtomicLoad, AtomicSwap and AtomicCompare return (E1.1.7, E1.1.10).
- An exclusive access gets the response of a normal access, never EXOKAY (A7.2.3).
- A read beat, or a write burst, of a supported burst gets SLVERR if one of its accesses returned `d_error`, and OKAY otherwise.
  A read beat answered OKAY returns the `d_data` of its accesses on its byte lanes.

It checks the B response of a write, and the response and the data on the active byte lanes of each R beat.
It checks that each R beat, and the B response, are first presented only once the TL-UL accesses they depend on have completed.
It checks that the monitor item of each burst holds all its beats.
A reset drops the bursts in flight and their TL-UL accesses, and the bursts sent after it are checked as before.

### Assertions

- `axi_sub_protocol_sva_if` checks the subordinate obligations of AMBA AXI H.c on the AXI port, IDs and RLAST included, and `axi_mgr_protocol_sva_if` the manager obligations, WLAST included, so a fault in the agent fails as well.
  Their knownness checks are the X checks on the AXI outputs of the DUT.
- `tlul_assert` checks the TL-UL protocol on the TL-UL port, where the DUT is the host.

Both run in every test.

### End-of-test checks

At the end of the test the scoreboard reports:

- A TL-UL access that belongs to no burst, or that still waits for its response.
- An AXI request that has not received all its responses.
- A TL-UL request that came after the last burst, or that still waits for `a_ready`, which it reads on the TL-UL interface.
- A test that checked a different number of bursts from the one it sent, less those that a reset dropped.

A reset in the middle of the test ends the checks of the bursts and requests that it drops.

## Reuse at top level

The environment is built to run passive inside a top-level testbench, one per converter:

- A passive `axi_to_tlul_env` brings the predictor, the scoreboard and the coverage into the top, and its agents keep only their monitors.
  Both agents are in `Monitor` mode, the AXI agent through an `axi_vip_if` in `Monitor` mode and the TL-UL agent through its `if_mode`, so neither drives the ports of the converter.
- For each converter, the top-level testbench connects an `axi_vip_if` to its AXI port, a `tl_if` to its TL-UL port, a `pins_if` to `instr_type_i`, and its clock and reset, each in the configuration scope of its own environment.
  It compiles the assertion cores of this testbench and elaborates each bind once, through its simulation tops or its configuration, owns the report server and sets `en_cov`.
- The predictor, the scoreboard and the coverage take everything from the monitors, so they check the converter the same way whatever drives it.
- The converter needs its TL-UL responses in request order, which the top keeps.
  When the devices of the top can answer in the request cycle, the TL-UL monitor is set for it and the environment takes the requests from its same-cycle port.
- In passive mode, the checks that need the number of bursts that a block test plans, the burst count and the request after the last burst, check against the AXI requests observed instead.
  The other end-of-test checks stay: a top-level test ends with its buses idle, as the TL-UL monitors and assertions of the top already require.
- The sequences stay at block level: in a top, the interconnect and the devices drive the converter.

## Tools

| Tool | Role | Version |
| :---- | :---- | :---- |
| Xcelium | Simulator | Pinned in [`tool_data.json`][tool_data.json] |
| DVSim | Build, run, regressions and coverage reports | Pinned in [`uv.lock`][uv.lock] |
| DVPlan | vPlan authoring and back-annotation of results | |

## Building and running tests

Simulations are built and run with [DVSim], from the simulation configuration `axi_to_tlul_sim_cfg.hjson`.
DVSim is in the nix shell of the repository, which finds Xcelium through the site EDA configuration that `$LOWRISC_EDA_CONFIG` names.
`nix develop` opens it, and this runs a single command in it from the repository root:

```console
nix run .#baremetal -- <command>
```

Run the smoke test:

```console
dvsim hw/ip/axi_to_tlul/dv/axi_to_tlul_sim_cfg.hjson -i axi_to_tlul_smoke
```

Run all the tests, or all of them with coverage:

```console
dvsim hw/ip/axi_to_tlul/dv/axi_to_tlul_sim_cfg.hjson -i all
dvsim hw/ip/axi_to_tlul/dv/axi_to_tlul_sim_cfg.hjson -i nightly
```

### Regressions

- `smoke`: `axi_to_tlul_smoke`.
- `all`: every test, each on the `reseed` count `axi_to_tlul_sim_cfg.hjson` gives it.
- `all_once`: every test once.
- `nightly`: the runs of `all`, with coverage.

The nightly regression of the project runs every test.

## File tree

```
hw/ip/axi_to_tlul/
  data/                         Testplan and vPlan.
  dv/
    axi_to_tlul_sim_cfg.hjson   DVSim simulation configuration.
    axi_to_tlul_sim.core        FuseSoC core for the sim target.
    doc/                        Block diagram.
    cov/                        Code coverage exclusions, each with its justification.
    tb/                         Testbench top: DUT, clock and reset, interfaces.
    sva/                        Bind of the TL-UL protocol checker.
    tests/                      Test classes and their knob classes.
    env/                        Environment, configuration, predictor, scoreboard and coverage.
    seq_lib/                    Sequences, in axi_to_tlul_seq_pkg.
```

## Testplan

The [testplan] holds the simulation testpoints and the stage of each.
A testpoint lists its tests once they exist in `axi_to_tlul_sim_cfg.hjson`.

## Verification plan

The vPlan, `data/axi_to_tlul_vplan.hjson`, holds the features to verify, grouped by where each is measured, with the requirement each one traces to.
Each feature links to its evidence: functional coverage, code coverage, assertions, test results, or a manual review where nothing can be measured.
It also gives the stage of each feature.

[testplan section]: #testplan
[vplan section]: #verification-plan
[verification stages]: ../../../../doc/proj/stages.md#hardware-ip-block-verification-stages
[specification]: ../../../../doc/ref/arch.md#axi-to-tl-ul-converter-specification
[tlul]: ../../../vendor/lowrisc_ip/ip/tlul/README.md
[testplan]: ../data/axi_to_tlul_testplan.hjson
[tb diagram]: doc/tb.svg
[axi agent]: ../../dv/axi_agent/README.md
[tl_agent]: ../../../vendor/lowrisc_ip/dv/sv/tl_agent/README.md
[tlul_assert]: ../../../vendor/lowrisc_ip/ip/tlul/rtl/tlul_assert.sv
[common_ifs]: ../../../vendor/lowrisc_ip/dv/sv/common_ifs/README.md
[dv_utils]: ../../../vendor/lowrisc_ip/dv/sv/dv_utils/README.md
[tool_data.json]: ../../../../tool_data.json
[uv.lock]: ../../../../uv.lock
[dvsim]: https://github.com/lowRISC/dvsim
