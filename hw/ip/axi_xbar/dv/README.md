<!--
Copyright lowRISC and contributors (COSMIC project).
Licensed under the Apache License, Version 2.0, see LICENSE for details.
SPDX-License-Identifier: Apache-2.0
-->

# AXI crossbar DV document

This document is the block-level verification strategy for the AXI crossbar.
It describes the testbench architecture, the origin of each component, the stimulus, the coverage model and the checking, and how to run the tests.
The [testplan][testplan section] holds the testpoints and the [vPlan][vplan section] holds the features to verify with their coverage, so neither is restated here.

## Goals

- Verify the PULP `axi_xbar` crossbar, which takes each transaction on one of its host ports to the device port that its address decodes to and answers the transactions that no rule of its address map matches with DECERR, through dynamic simulation with a UVM testbench.
- Run the tests of the [testplan][testplan section] towards closing code and functional coverage on the crossbar and its sub-modules.

No formal testbench is planned.

## Current status

This document is the specification of the complete DV environment, not a record of its current state.
Parts of it are not in the tree yet.
The stages and their checklists are defined in [stages.md][verification stages].

## Design features

These documents describe the design, and this document does not restate them:

- The PULP documentation of the [crossbar][pulp xbar], with its [demultiplexer][pulp demux] and [multiplexer][pulp mux]: the address map, the decode errors, the ID that each device port sees, and the ordering of transactions with the same ID.
- AMBA AXI and ACE protocol specification, issue H.c: handshakes (A3.2), burst addressing (A3.4.1), responses (A3.4.5), transaction identifiers and ordering (A5, A6), exclusive accesses (A7.2) and atomic transactions (E1.1).
- The configuration and the address map of the crossbar instance `u_axi_xbar` in `top_chip_system.sv`, built from `top_pkg`.

The expected results come from these documents only.
Where the RTL disagrees with them, the test fails and the disagreement is raised as an issue.

## Out of scope

- The integration of the crossbar in a top: the hosts and the devices on its ports.
  The top-level testplans cover them.
- The default device port and changes to the address map at run time.
  The top that instantiates the crossbar disables the default port and gives it a constant address map, and so does the testbench.
- Other configurations of the crossbar.
- The sub-modules on their own: the PULP demultiplexers, multiplexers, error subordinates, ID prefixes and register cuts.
  They are verified here through the crossbar ports.

## Testbench architecture

The environment is plain UVM.
It drives the host ports with AXI manager agents, answers the device ports with AXI subordinate agents, both from the [AXI agent], and builds everything else on `uvm_pkg` classes.

### Block diagram

![AXI crossbar block-level testbench][tb diagram]

### Verification components

The components come from three sources:

- **Reuse**: taken as it is.
- **Reuse and extend**: a shared component, extended for every environment that uses it.
- **Build**: written for this environment.

The last column says which components a passive environment keeps, as when it runs inside a top-level testbench.

| Component | Origin | Location | Kept in passive mode |
| :---- | :---- | :---- | :---- |
| `axi_xbar_base_test`, the tests derived from it and their knob classes | Build | `tests/` | No |
| `axi_xbar_seq_cfg`, the stimulus knobs, randomized once per run | Build | `seq_lib/` | No |
| `axi_xbar_main_vseq` and `axi_xbar_txn_seq` | Build | `seq_lib/` | No |
| `axi_xbar_env` and `axi_xbar_env_cfg` | Build | `env/` | Yes |
| `axi_xbar_predictor`, with its expectation `axi_xbar_exp_item` | Build | `env/` | Yes |
| `axi_xbar_scoreboard` | Build | `env/` | Yes |
| `axi_xbar_env_cov`, the functional coverage model | Build | `env/` | Yes |
| `axi_mgr_agent` and `axi_sub_agent`, whose manager agent drives `AWATOP` and keeps to the request rules of atomic transactions, whose subordinate agent answers atomic transactions, and whose monitors publish the first cycle each response beat is presented, pair the R beats of an atomic transaction with its AW and report a W beat left with no AW | Reuse and extend | [`hw/ip/dv/axi_agent`][axi agent] | Monitor only |
| `axi_vip_if`, one per port, which carries `AWATOP` in every mode | Reuse and extend | `hw/ip/dv/axi_agent/axi_vip` | Yes |
| `axi_mgr_protocol_sva_if` and `axi_sub_protocol_sva_if`, bound to every `axi_if`, which also accept the request rules and the R beats of an atomic transaction (E1.1.3, E1.1.7) | Reuse and extend | `hw/ip/dv/axi_agent/sva` | Yes |
| `clk_rst_if` | Reuse | [`common_ifs`][common_ifs] | Yes |
| `dv_report_server` and the `dv_utils` macros | Reuse | [`dv_utils`][dv_utils] | Macros only |

### Top level testbench

`tb.sv` instantiates:

- `clk_rst_if`, the single clock and reset.
- The DUT `axi_xbar` as `dut`, with the configuration, the AXI types and the address map of `u_axi_xbar` in `top_chip_system.sv`, the default device port disabled and test mode off.
- One `axi_vip_if` in manager mode on each host port, and one in subordinate mode on each device port, with the widths of that port.

It hands the address map to the test through the configuration database.
`axi_xbar_sim_cfg.hjson` also compiles the bind modules listed in `sim_tops`.
`axi_mgr_protocol_bind` and `axi_sub_protocol_bind` bind the AXI protocol assertions to every `axi_if`, so each port is checked as a manager and as a subordinate.

### Environment configuration

`axi_xbar_env_cfg` holds:

- The clock and reset interface.
- `m_addr_map`, the address map that the DUT takes.
- `m_dev_cfg`, the settings and the memory of the subordinate agent on each device port, with random READY delays and responses in any order across IDs.
  A byte of the memory that no write reached reads as a hash of its address, and the read data is zero outside the lanes of each beat.
- `m_bus_bytes` and `m_host_id_width`, the width of the data buses and of the host port IDs, which the environment reads from the buses.
- `m_num_txns`, the exact number of transactions on the host ports that the scoreboard must check, which the test sets so that a run cannot pass without checks.
- `is_active`, which sets whether the environment is active or passive, and with it the mode of every agent.
- `en_cov`, which `+en_cov=1` sets.

The knobs of the stimulus are not part of the environment configuration.
They sit in `axi_xbar_seq_cfg`, which the test creates and hands to the virtual sequence.

### Agents and models

The AXI manager agent of each host port is active.
It drives the five channels of the port, the way a host does in a system, and its monitor publishes every request and every completed transaction.

The AXI subordinate agent of each device port is active, and stands for the device behind the port.
It answers from its own memory, with the READY policy of its configuration and the latency, error and USER values that a response sequence picks for each transaction.
Its monitor publishes every request and every completed transaction.
The read data differs from address to address, so most beats that the crossbar repeats, drops or moves to another lane show in the comparison.

## Stimulus strategy

### Test sequences

All the sequences live in `seq_lib/`, next to `env/` and `tests/`, in the package `axi_xbar_seq_pkg`.
That package depends on the environment and not the other way round, so a top-level testbench that only reuses the passive environment compiles no sequence.
The sequences come in layers, from the lowest:

- **Transactions**: `axi_xbar_txn_seq` sends one transaction on one host port: a read or a write, FIXED, INCR or WRAP, of any size and length, with full or random strobes, random ID, `AxCACHE`, `AxPROT`, `AxQOS` and USER, within the address range that it is given.
  Some access the first byte of the range and some its last byte.
  The other tests also send exclusive accesses and atomic transactions of each kind that E1.1.6 encodes, which the manager agent drives on `AWATOP`.
- **Scenarios**: `axi_xbar_main_vseq` runs the traffic of every host port at once.
  Each transaction goes to the address range of a device, or to an address range that no rule matches, both taken from the address map.
  Each host port starts with a read and a write to every device and to one unmapped range, in random order.
  It starts a response sequence on each device port for the whole run.
  It stops cleanly at a reset and starts again after it.

In the smoke test each host port has one transaction in flight at a time.
The other tests keep several in flight on each port, with the same and with different IDs, to one device or to several.
No sequence checks the crossbar behaviour: the scoreboard does.

`axi_xbar_seq_cfg` holds the knobs of a run: the number of transactions of each host port, the shares of writes, of unmapped addresses and of FIXED and WRAP bursts, the longest INCR burst, the share of write beats with random strobes and the longest device latency.
The other tests add the number of transactions in flight, the shares of exclusive accesses, atomic transactions and device error responses, and the READY delays on the host ports.
`axi_xbar_main_test` creates it through the factory, randomizes it once and hands it to the main sequence.

Each test has its own class.
`axi_xbar_main_test` runs the main sequence with `axi_xbar_seq_cfg` as it is.
The other tests narrow the knobs with a derived class of `axi_xbar_seq_cfg`, which the factory puts in place of the base class.

### Test list strategy

The [testplan] is the authority for the list of tests.

Randomized:

- The knobs of a run, then each transaction from them: host port, direction, target, address and where it sits in its range, burst type, size, length, strobes, ID and attributes.
- The READY delays and the read data of the devices, and the latency, error and USER values of their responses.
- When a reset hits the traffic.

Directed:

- Nothing at block level.
  The tests reach their corners, such as the first byte after an address range, by narrowing the knobs.

Stage split:

- V1 covers the nominal path: `axi_xbar_smoke`, with the scoreboard and the assertions on.
- V2 covers every other testpoint.

## Coverage

The [vPlan][vplan section] is the authority for the coverage expected.
Each vPlan feature links to its evidence: a covergroup, a code coverage metric, an assertion, or a test result.

### Functional coverage

`axi_xbar_env_cov` is built when `+en_cov=1` is set, which the DVSim coverage mode does.
It samples the expectation of each request from the predictor, which takes everything from the monitors, so it works the same in passive mode.
The vPlan maps each covergroup to the features it covers.

### Code coverage

DVSim collects code coverage with `--cov`, and the `nightly` regression enables it.
Exclusions sit in `cov/`, listed in `axi_xbar_sim_cfg.hjson`, and each one carries a written justification and is reviewed.

## Self-checking strategy

Three mechanisms check the design:

1. The scoreboard compares each transaction on a host port with the transaction that its device port carries, and its response with the response of the device, or with the decode error that the predictor expects.
2. Assertions check the AXI protocol on every port, in both roles, and known values on the outputs of the DUT.
3. End-of-test checks catch transactions left unanswered or unchecked and tests that checked too little.

### Predictor

`axi_xbar_predictor` is the reference model of the crossbar, kept apart from the comparisons.
It takes each request on a host port from the monitor of that port, never from a sequence or a driver, and publishes where it goes, as the PULP documentation gives it:

- The device port of the rule of the address map whose range holds the address of the request, from its start address up to, but not including, its end address.
  When several rules match, the rule at the highest position wins.
- A decode error when no rule matches, since the default device port is disabled.
- The ID on the device port: the index of the host port above the ID of the request.

The crossbar carries the rest of the request, the write data and the responses unchanged, since each host port has direct wires to every device port and the multiplexers only extend the ID.

### Scoreboard

`axi_xbar_scoreboard` takes the completed transactions of every port from the monitors.
It pairs each transaction on a device port with the oldest routed expectation of the same direction and device ID, and each transaction on a host port with the oldest expectation of the same host port, direction and ID.
Transactions with the same ID and direction complete in request order on both sides (A5.1), so the pairing needs no other information.

For a routed transaction, it checks:

- That it reached the device port of its expectation, and no other.
- That the device port carries the same request: address, length, size, burst type, `AxLOCK`, `AxCACHE`, `AxPROT`, `AxQOS`, `AxREGION`, `AWATOP` and USER, with the ID of the expectation.
- That a write carries the same W beats: strobes, data on the strobed byte lanes and `WUSER`.
- That the host port gets the response of the device: the B response and `BUSER` of a write, and the number of R beats, their responses, `RUSER` and the data on the byte lanes of each beat for a read.
- That the host port presents no response beat before the device port gave it.

A transaction that no rule matches gets DECERR on its B response, or on each of its len + 1 R beats, with known USER signals and read data, and appears on no device port.
An atomic transaction that no rule matches also gets DECERR on the read data of AtomicLoad, AtomicSwap and AtomicCompare.
Every request accepted on a device port must complete there.
A reset drops the expectations in flight, and the transactions sent after it are checked as before.

### Assertions

- `axi_sub_protocol_sva_if` checks the subordinate obligations of AMBA AXI H.c on every port, and `axi_mgr_protocol_sva_if` the manager obligations, so a fault in an agent fails as well as one in the DUT.
- Their knownness checks are the X checks on the outputs of the DUT, except on the USER signals, `AxPROT`, `AxQOS` and `AxREGION`.
  The scoreboard compares those with the other side of the crossbar, and checks that the USER signals and the read data of a decode error are known.

Both run in every test.

### End-of-test checks

At the end of the test the scoreboard reports:

- A request on a host port that has not received all its responses.
- A routed request that never completed on its device port, a transaction on a device port that matches no routed request, and a request accepted on a device port that never completed.
- A test that checked a different number of transactions from the one it sent, less those that a reset dropped.

The AXI monitors report a W beat left with no AW.

## Reuse at top level

The environment is built to run passive inside a top-level testbench:

- A passive `axi_xbar_env` brings the predictor, the scoreboard and the coverage into the top, and its agents keep only their monitors, each through an `axi_vip_if` in `Monitor` mode, so none drives the ports of the crossbar.
- The top-level testbench connects an `axi_vip_if` to each port of the crossbar, and its clock and reset, each in the configuration scope of its own agent.
  It hands the environment the address map of its crossbar, compiles the assertion cores of this testbench and elaborates each bind once, through its simulation tops or its configuration, owns the report server and sets `en_cov`.
- The predictor, the scoreboard and the coverage take everything from the monitors, so they check the crossbar the same way whatever drives it.
- In passive mode, the check of the number of transactions, which only a block test knows, checks against the requests observed on the host ports instead.
  The other end-of-test checks stay, so a top-level test must end with its buses idle, every read and write that a host started answered (#943).
- The sequences stay at block level: in a top, the hosts and the devices drive the crossbar.

## Tools

| Tool | Role | Version |
| :---- | :---- | :---- |
| Xcelium | Simulator | Pinned in [`tool_data.json`][tool_data.json] |
| DVSim | Build, run, regressions and coverage reports | Pinned in [`uv.lock`][uv.lock] |
| DVPlan | vPlan authoring and back-annotation of results | |

## Building and running tests

Simulations are built and run with [DVSim], from the simulation configuration `axi_xbar_sim_cfg.hjson`.
DVSim is in the nix shell of the repository, which finds Xcelium through the site EDA configuration that `$LOWRISC_EDA_CONFIG` names.
`nix develop` opens it, and this runs a single command in it from the repository root:

```console
nix run .#baremetal -- <command>
```

Run the smoke test:

```console
dvsim hw/ip/axi_xbar/dv/axi_xbar_sim_cfg.hjson -i axi_xbar_smoke
```

Run all the tests, or all of them with coverage:

```console
dvsim hw/ip/axi_xbar/dv/axi_xbar_sim_cfg.hjson -i all
dvsim hw/ip/axi_xbar/dv/axi_xbar_sim_cfg.hjson -i nightly
```

### Regressions

- `smoke`: `axi_xbar_smoke`.
- `all`: every test, each on the `reseed` count `axi_xbar_sim_cfg.hjson` gives it.
- `all_once`: every test once.
- `nightly`: the runs of `all`, with coverage.

The nightly regression of the project runs every test.

## File tree

```
hw/ip/axi_xbar/
  data/                       Testplan and vPlan.
  dv/
    axi_xbar_sim_cfg.hjson    DVSim simulation configuration.
    axi_xbar_sim.core         FuseSoC core for the sim target.
    doc/                      Block diagram.
    cov/                      Code coverage exclusions, each with its justification.
    tb/                       Testbench top: DUT, address map, clock and reset, interfaces.
    tests/                    Test classes and their knob classes.
    env/                      Environment, configuration, predictor, scoreboard and coverage.
    seq_lib/                  Sequences, in axi_xbar_seq_pkg.
```

## Testplan

The [testplan] holds the simulation testpoints and the stage of each.
A testpoint lists its tests once they exist in `axi_xbar_sim_cfg.hjson`.

## Verification plan

The vPlan, `data/axi_xbar_vplan.hjson`, holds the features to verify, grouped by where each is measured, with the requirement each one traces to.
Each feature links to its evidence: functional coverage, code coverage, assertions, test results, or a manual review where nothing can be measured.
It also gives the stage of each feature.

[testplan section]: #testplan
[vplan section]: #verification-plan
[verification stages]: ../../../../doc/proj/stages.md#hardware-ip-block-verification-stages
[pulp xbar]: ../../../vendor/pulp_axi/doc/axi_xbar.md
[pulp demux]: ../../../vendor/pulp_axi/doc/axi_demux.md
[pulp mux]: ../../../vendor/pulp_axi/doc/axi_mux.md
[testplan]: ../data/axi_xbar_testplan.hjson
[tb diagram]: doc/tb.svg
[axi agent]: ../../dv/axi_agent/README.md
[common_ifs]: ../../../vendor/lowrisc_ip/dv/sv/common_ifs/README.md
[dv_utils]: ../../../vendor/lowrisc_ip/dv/sv/dv_utils/README.md
[tool_data.json]: ../../../../tool_data.json
[uv.lock]: ../../../../uv.lock
[dvsim]: https://github.com/lowRISC/dvsim
