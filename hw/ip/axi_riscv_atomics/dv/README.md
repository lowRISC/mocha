<!--
Copyright lowRISC and contributors (COSMIC project).
Licensed under the Apache License, Version 2.0, see LICENSE for details.
SPDX-License-Identifier: Apache-2.0
-->

# AXI RISC-V atomics DV document

This document is the block-level verification strategy for the AXI RISC-V atomics adapter.
It describes the testbench architecture, the origin of each component, the stimulus, the coverage model and the checking, and how to run the tests.
The [testplan][testplan section] holds the testpoints and the [vPlan][vplan section] holds the features to verify with their coverage, so neither is restated here.

## Goals

- Verify the PULP `axi_riscv_atomics_wrap` adapter, which handles the exclusive accesses (LR/SC) and the atomic transactions (AMOs) that reach its subordinate port, so the memory behind its manager port needs no support for either, through dynamic simulation with a UVM testbench.
- Run the tests of the [testplan][testplan section] towards closing code and functional coverage on the adapter, including its PULP sub-modules `axi_riscv_amos`, `axi_riscv_amos_alu`, `axi_riscv_lrsc` and `axi_res_tbl`, which are part of the DUT.
- Take every expected result from the specifications, and report each place where they are silent or the RTL disagrees with them.

No formal testbench is planned.

## Current status

This document is the specification of the complete DV environment, not a record of its current state.
Parts of it are not in the tree yet.
The stages and their checklists are defined in [stages.md][verification stages].

## Design features

These documents describe the design, and this document does not restate them:

- AMBA AXI and ACE protocol specification, issue H.c: exclusive accesses (A7.2) and atomic transactions (E1.1).
- RISC-V unprivileged ISA: the A extension (LR/SC and AMOs) and the RVWMO memory model.
- RISC-V CHERI specification (RVY): the capability forms LR.Y, SC.Y and AMOSWAP.Y.
- The PULP documentation of the adapter, [`hw/vendor/axi_riscv_atomics/README.md`][pulp doc].

The expected results come from these documents only.
Where the RTL disagrees with them, the test fails and the disagreement is raised as an issue.

## Out of scope

- The integration of the adapter in a top: the interconnect in front of its subordinate port and the memory behind its manager port.
  The top-level testplans cover them.
- The sub-modules on their own: the PULP AMO and LR/SC adapters.
  They are verified here through the adapter ports.

## Testbench architecture

The environment is plain UVM.
It drives the subordinate port with the AXI manager agent, answers the manager port with the AXI subordinate agent, both from the [AXI agent], and builds everything else on `uvm_pkg` classes.

### Block diagram

![AXI RISC-V atomics block-level testbench][tb diagram]

### Verification components

The components come from three sources:

- **Reuse**: taken as it is.
- **Reuse and extend**: a shared component, extended for every environment that uses it.
- **Build**: written for this environment.

The last column says which components a passive environment keeps, as when it runs inside a top-level testbench.

| Component | Origin | Location | Kept in passive mode |
| :---- | :---- | :---- | :---- |
| `axi_riscv_atomics_base_test`, the tests derived from it and their knob classes | Build | `tests/` | No |
| `axi_riscv_atomics_seq_cfg`, the stimulus knobs, randomized once per run | Build | `seq_lib/` | No |
| `axi_riscv_atomics_seq_item`, one access of a hart | Build | `seq_lib/` | No |
| `axi_riscv_atomics_main_vseq` and `axi_riscv_atomics_access_seq` | Build | `seq_lib/` | No |
| `axi_riscv_atomics_env` and `axi_riscv_atomics_env_cfg` | Build | `env/` | Yes |
| `axi_riscv_atomics_predictor`, with its expectation `axi_riscv_atomics_exp_item` | Build | `env/` | Yes |
| `axi_riscv_atomics_scoreboard` | Build | `env/` | Yes |
| `axi_riscv_atomics_env_cov`, the functional coverage model | Build | `env/` | Yes |
| `axi_mgr_agent` and `axi_sub_agent`, whose monitors also publish the first cycle each transfer is presented, pair the R beats of an atomic transaction with its AW and report a W beat left with no AW, and whose subordinate agent keeps the tag of each 16-byte word | Reuse and extend | [`hw/ip/dv/axi_agent`][axi agent] | Monitor only |
| `axi_vip_if`, one per port, which carries `AWATOP` in every mode | Reuse and extend | `hw/ip/dv/axi_agent/axi_vip` | Yes |
| `axi_mgr_protocol_sva_if` and `axi_sub_protocol_sva_if`, bound to every `axi_if`, which also accept the R beats of an atomic transaction | Reuse and extend | `hw/ip/dv/axi_agent/sva` | Yes |
| `clk_rst_if` | Reuse | [`common_ifs`][common_ifs] | Yes |
| `dv_report_server` and the `dv_utils` macros | Reuse | [`dv_utils`][dv_utils] | Macros only |

### Top level testbench

`tb.sv` instantiates:

- `clk_rst_if`, the single clock and reset.
- The DUT `axi_riscv_atomics_wrap` as `dut`, with the AXI widths and types of `top_pkg`, the package of the top that instantiates the adapter, `RISCV_WORD_WIDTH` 64 and one write in flight.
- `dut_slv` and `dut_mst`, the PULP `AXI_BUS` interfaces that the ports of the adapter take, assigned from and to the request and response structures of `top_pkg`.
- `u_slv_axi_vip_if`, an `axi_vip_if` in manager mode on the subordinate port, and `u_mst_axi_vip_if`, an `axi_vip_if` in subordinate mode on the manager port.

`axi_riscv_atomics_sim_cfg.hjson` also compiles the bind modules listed in `sim_tops`.
`axi_mgr_protocol_bind` and `axi_sub_protocol_bind` bind the AXI protocol assertions to both `axi_if`, so each port is checked as a manager and as a subordinate.

### Environment configuration

`axi_riscv_atomics_env_cfg` holds:

- The clock and reset interface.
- `m_sub_cfg`, the settings and the memory of the subordinate agent, whose memory reads as a random nonzero byte where nothing was written.
- `m_bus_bytes`, the width of the data buses, which the environment reads from the bus.
- `m_num_accesses` and `m_num_of_kind`, the exact number of accesses that the scoreboard must check and how many of each kind, which the test sets so that a run cannot pass without checks.
- `is_active`, which sets whether the environment is active or passive, and with it the mode of both agents.
- `en_cov`, which `+en_cov=1` sets.

The knobs of the stimulus are not part of the environment configuration.
They sit in `axi_riscv_atomics_seq_cfg`, which the test creates and hands to the virtual sequence.

### Agents and models

The AXI manager agent is active.
It drives the subordinate port of the DUT, the way an interconnect does in a system, and its monitor publishes every request with the first cycle it was presented, and every completed access.

The AXI subordinate agent is active, and stands for the memory behind the manager port.
It answers from its own memory, with the READY, latency and error policy of its configuration.
Its monitor publishes every request with the first cycle it was presented, and every completed transaction, and the agent publishes the error policy it chose for each transaction in its acceptance records.
It reports an atomic transaction that reaches it.

## Stimulus strategy

### Test sequences

All the sequences live in `seq_lib/`, next to `env/` and `tests/`, in the package `axi_riscv_atomics_seq_pkg`.
That package depends on the environment and not the other way round, so a top-level testbench that only reuses the passive environment compiles no sequence.
The sequences come in layers, from the lowest:

- **Accesses**: `axi_riscv_atomics_access_seq` sends one access of a RISC-V hart: a load, a store, an LR, an SC or an AMO, with the hart's AXI ID.
  `axi_riscv_atomics_seq_item` holds the access and keeps only the constraints that make it legal.
- **Scenarios**: `axi_riscv_atomics_main_vseq` picks the accesses of the whole run from the knobs and runs them.
  Every run starts with an SC of each kind, after its LR, after a store to its word and with no LR, then a load of the word.
  It stops cleanly at a reset and starts again after it.

In the smoke test, LR and SC use words that sit in the first doubleword of a 256-byte block of their own, at either half of it for a 4-byte word, so the 128 bytes that a subordinate may monitor for one of them never hold another.
Loads and stores of data use a 4KB page after these blocks, all in the memory region that starts at `top_pkg::DRAMBase`.
The other tests also put stores, bursts and the writes of other harts on and next to reserved words, and give the capability forms 16-byte words of their own.
Several harts present accesses at once, and the other tests also present an AMO between the AW and W handshakes of an earlier store.
An AMO keeps its ID free of any other outstanding transaction until both its responses have arrived (E1.1.4).
No sequence checks the adapter behaviour: the scoreboard does.

`axi_riscv_atomics_seq_cfg` holds the knobs of a run: the number of accesses and of harts, the number of words that LR and SC use, the shares of LR/SC and of stores, the share of stores that break a reservation, and the share of SCs with no LR before them.
`axi_riscv_atomics_main_test` creates it through the factory, randomizes it once and hands it to the main sequence.

Each test has its own class.
`axi_riscv_atomics_main_test` runs the main sequence with `axi_riscv_atomics_seq_cfg` as it is.
The other tests narrow the knobs with a derived class of `axi_riscv_atomics_seq_cfg`, which the factory puts in place of the base class.

### Test list strategy

The [testplan] is the authority for the list of tests.

Randomized:

- The knobs of a run, then each access from them: kind, hart, word, size and data.
- The READY and response delays, the read data where nothing was written, and the error responses of the subordinate agent.
- When a reset hits the traffic.

Directed:

- The SC of each kind that starts every run.

Stage split:

- V1 covers the nominal path: `axi_riscv_atomics_smoke`, with the scoreboard and the assertions on.
- V2 covers every other testpoint, and functional and code coverage to the vPlan goals.
- V3 closes coverage to 100% with reviewed exclusions, with every seed passing.

## Coverage

The [vPlan][vplan section] is the authority for the coverage expected.
Each vPlan feature links to its evidence: a covergroup, a code coverage metric, an assertion, or a test result.

### Functional coverage

`axi_riscv_atomics_env_cov` is built when `+en_cov=1` is set, which the DVSim coverage mode does.
It samples the accesses completed on the subordinate port, and the requests and transactions of both ports for the covergroups that count accesses in flight.
It samples from the monitors only, so it works the same in passive mode.
The vPlan maps each covergroup to the features it covers.

### Code coverage

DVSim collects code coverage with `--cov`, and the `nightly` regression enables it.
The targets are those of the stages: 90% of each metric at V2 and 100% at V3.
Exclusions sit in `cov/`, listed in `axi_riscv_atomics_sim_cfg.hjson`, and each one carries a written justification and is reviewed.

## Self-checking strategy

Three mechanisms check the design:

1. The scoreboard compares each access on the subordinate port, and each transaction on the manager port, with what the predictor expects.
2. Assertions check the AXI protocol on both ports, in both roles, and known values on the outputs of the DUT.
3. End-of-test checks catch accesses and transactions left unchecked and tests that checked too little.

### Predictor

`axi_riscv_atomics_predictor` is the reference model of the adapter, kept apart from the comparisons.
It takes the requests and the completed accesses on the subordinate port from the AXI manager monitor, never from a sequence or a driver.
It keeps a byte memory, the capability tag of each 16-byte word, and one exclusive access monitor per AXI ID.
A byte that no access wrote reads as the default byte of the subordinate agent, with its tag clear.
The outcome of an SC follows A7.2.

- A plain read returns OKAY and the memory, a plain write returns OKAY and updates the memory.
- An exclusive read (LR) returns EXOKAY and the memory.
  Its ID then monitors the bytes it read, which replaces what the ID monitored before.
- An exclusive write (SC) succeeds only if its ID monitors the same location with the attributes that A7.2.4 lists.
  It then returns EXOKAY and updates the memory, otherwise it returns OKAY and leaves the memory unchanged.
- A write to monitored bytes ends the monitoring of those bytes for every ID, whichever ID or access kind made it.
  A write to bytes near them may end it too, since a subordinate may monitor up to 128 bytes (A7.2.4), and the model accepts both outcomes for the next SC.
- An AMO returns the old value of its bytes and writes the result of its operation, as the A extension defines it for each opcode, and counts as a write for the monitors.
- The capability forms follow the same rules on their 16 bytes, and also read and write the tag of the word.
  A 16-byte write sets the tag from WUSER, and any narrower write to the word clears it.
- An error response from the manager port reaches the access that caused it.
  The predictor takes the error of each beat from the acceptance record of the transaction and the error regions of the subordinate agent.
- The manager port carries the same read for a load or an LR, the same write for a store or a successful SC, a read and then a write for an AMO, and nothing for a failed SC.

When several accesses are in flight, the predictor keeps every history of the accesses that AXI and the atomicity of the A extension allow at the ports of the adapter, and that agrees with all the responses seen so far.
Each response must fit at least one of them.
The program order of each hart is not visible at these ports, and the top checks it.

### Scoreboard

`axi_riscv_atomics_scoreboard` pairs each access completed on the subordinate port with its expectation and checks the B response of a write, and the number of R beats, their responses, their data on the byte lanes that carry data and the tag of a capability for a read.
It checks that each SC of the testbench strobes its whole word, as an SC of the A extension writes it.
It pairs each transaction on the manager port with the access that needs it and checks its request, the bytes it writes and the tag of a capability.
The checks of the request and of its timing follow the memory type of the access (A4.3.1, A4.4).
For a Device Non-bufferable access, the request keeps the attributes that A4.3.1 protects for a Non-modifiable access, and the transaction is not presented before the access is on the subordinate port and completes no later than the access, since such an access is neither prefetched nor answered before its final destination answers (A4.4.1).
A failed SC therefore never reaches memory, and an AMO writes its result once.
It times each AMO that has no other access in flight, from its AW handshake to its last response, and checks that it takes no longer than twice its read plus its write on the manager port.
A reset cancels the expectations in flight and their counts and clears the reservations.
A write in flight at the reset leaves its bytes and tags unknown, and their next successful read sets them, as for a first read.

### Assertions

- `axi_sub_protocol_sva_if` checks the subordinate obligations of AMBA AXI H.c on both ports, and `axi_mgr_protocol_sva_if` the manager obligations, so a fault in an agent fails as well as one in the DUT.
- Their knownness checks are the X checks on the outputs of the DUT.

Both run in every test.

### End-of-test checks

At the end of the test the scoreboard reports:

- An access or a transaction on the manager port that was never checked.
- A request on either port that never received all its responses, a partial burst, or a W beat with no AW.
- A test whose number of accesses of each kind differs from the one it planned.

## Reuse at top level

The environment is built to run passive inside a top-level testbench, one per adapter:

- A passive `axi_riscv_atomics_env` brings the predictor, the scoreboard and the coverage into the top, and its agents keep only their monitors, each through an `axi_vip_if` in `Monitor` mode, so neither drives the ports of the adapter.
- For each adapter, the top-level testbench connects an `axi_vip_if` to each of its two ports, and its clock and reset, each in the configuration scope of its own agent in its own environment, so that the mode of each interface agrees with `is_active`.
  It adds the bind modules of this testbench to its `sim_tops`, owns the report server and sets `en_cov`.
- The predictor keeps its own memory, and a byte or a tag that no observed access wrote takes its value from its first successful read on the manager port instead of the subordinate agent.
  This needs the adapter to be the only writer of the memory behind it, as the PULP documentation requires.
- The errors come from the responses that the manager-port monitor sees, since a passive subordinate agent publishes no acceptance records.
- In passive mode the scoreboard skips the access counts, which only a block test knows, and keeps its other end-of-test checks: a top-level test ends with its buses idle, and a transaction on the manager port with no access still fails.
- The sequences stay at block level: in a top, the harts and the memory drive the adapter.

## Tools

| Tool | Role | Version |
| :---- | :---- | :---- |
| Xcelium | Simulator | Pinned in [`tool_data.json`][tool_data.json] |
| DVSim | Build, run, regressions and coverage reports | Pinned in [`uv.lock`][uv.lock] |
| DVPlan | vPlan authoring and back-annotation of results | |

## Building and running tests

Simulations are built and run with [DVSim], from the simulation configuration `axi_riscv_atomics_sim_cfg.hjson`.
DVSim is in the nix shell of the repository, which finds Xcelium through the site EDA configuration that `$LOWRISC_EDA_CONFIG` names.
`nix develop` opens it, and this runs a single command in it from the repository root:

```console
nix run .#baremetal -- <command>
```

Run the smoke test:

```console
dvsim hw/ip/axi_riscv_atomics/dv/axi_riscv_atomics_sim_cfg.hjson -i axi_riscv_atomics_smoke
```

Run all the tests, or all of them with coverage:

```console
dvsim hw/ip/axi_riscv_atomics/dv/axi_riscv_atomics_sim_cfg.hjson -i all
dvsim hw/ip/axi_riscv_atomics/dv/axi_riscv_atomics_sim_cfg.hjson -i nightly
```

### Regressions

- `smoke`: `axi_riscv_atomics_smoke`.
- `all`: every test, each on the `reseed` count `axi_riscv_atomics_sim_cfg.hjson` gives it.
- `all_once`: every test once.
- `nightly`: the runs of `all`, with coverage.

The nightly regression of the project runs every test.

## File tree

```
hw/ip/axi_riscv_atomics/
  data/                               Testplan and vPlan.
  dv/
    axi_riscv_atomics_sim_cfg.hjson   DVSim simulation configuration.
    axi_riscv_atomics_sim.core        FuseSoC core for the sim target.
    doc/                              Block diagram.
    cov/                              Code coverage exclusions, each with its justification.
    tb/                               Testbench top: DUT, clock and reset, interfaces.
    tests/                            Test classes and their knob classes.
    env/                              Environment, configuration, predictor, scoreboard and coverage.
    seq_lib/                          Sequences and the access item, in axi_riscv_atomics_seq_pkg.
```

## Testplan

The [testplan] holds the simulation testpoints and the stage of each.
A testpoint lists its tests once they exist in `axi_riscv_atomics_sim_cfg.hjson`.

## Verification plan

The vPlan, `data/axi_riscv_atomics_vplan.hjson`, holds the features to verify, grouped by where each is measured, with the requirement each one traces to.
Each feature links to its evidence: functional coverage, code coverage, assertions, test results, or a manual review where nothing can be measured.
It also gives the stage of each feature.

[testplan section]: #testplan
[vplan section]: #verification-plan
[verification stages]: ../../../../doc/proj/stages.md#hardware-ip-block-verification-stages
[pulp doc]: ../../../vendor/axi_riscv_atomics/README.md
[testplan]: ../data/axi_riscv_atomics_testplan.hjson
[tb diagram]: doc/tb.svg
[axi agent]: ../../dv/axi_agent/README.md
[common_ifs]: ../../../vendor/lowrisc_ip/dv/sv/common_ifs/README.md
[dv_utils]: ../../../vendor/lowrisc_ip/dv/sv/dv_utils/README.md
[tool_data.json]: ../../../../tool_data.json
[uv.lock]: ../../../../uv.lock
[dvsim]: https://github.com/lowRISC/dvsim
