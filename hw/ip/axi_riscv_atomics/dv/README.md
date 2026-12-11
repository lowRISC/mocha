<!--
Copyright lowRISC and contributors (COSMIC project).
Licensed under the Apache License, Version 2.0, see LICENSE for details.
SPDX-License-Identifier: Apache-2.0
-->

# AXI RISC-V atomics DV document

## Goals

Verify the PULP `axi_riscv_atomics_wrap` adapter as `top_chip_system.sv` instantiates it on the DRAM path: 64-bit addresses and data, the device-side ID width of the main crossbar, `RISCV_WORD_WIDTH` 64 and one write in flight.
The adapter handles the exclusive accesses (LR/SC) and the atomic transactions (AMOs) that reach its subordinate port, so the DRAM behind its manager port needs no support for either.

The testpoints and the coverage plan are in the [testplan](../data/axi_riscv_atomics_testplan.hjson).

## Specifications

- AMBA AXI and ACE protocol specification, issue H.c: exclusive accesses (A7.2) and atomic transactions (E1.1).
- RISC-V unprivileged ISA: the A extension (LR/SC and AMOs) and the RVWMO memory model.
- RISC-V CHERI specification: the capability forms LR.C, SC.C and AMOSWAP.C.
- The PULP documentation of the adapter, [`hw/vendor/axi_riscv_atomics/README.md`](../../../vendor/axi_riscv_atomics/README.md).

The expected results come from these documents only.
Where the RTL disagrees with them, the test fails and the disagreement is raised as an issue.

## Testbench

![Testbench](doc/tb.svg)

`tb.sv` instantiates the DUT with the parameters of `top_chip_system.sv` and wraps each of its ports in an `axi_vip_if`.
An AXI manager agent drives the subordinate port of the DUT, the way the main crossbar does in the chip.
An AXI subordinate agent answers the manager port from its memory, the way the DRAM does.
The AXI protocol assertions are bound to both interfaces, so each port is checked as a manager and as a subordinate.
Their knownness checks are the X checks on the outputs of the DUT.

| Component | Role |
|-----------|------|
| `axi_mgr_agent` | Drives the subordinate port of the DUT. Its monitor publishes every request and every completed access. |
| `axi_sub_agent` | Answers the manager port of the DUT from its memory, with the READY, latency and error policy of its configuration. Its monitor publishes every request and every completed transaction. It reports an atomic transaction that reaches it. |
| `axi_riscv_atomics_predictor` | Reference model. Takes the requests and the completed accesses on the subordinate port and publishes what each access returns and what the manager port carries for it. |
| `axi_riscv_atomics_scoreboard` | Compares each access with its expectation, and each transaction on the manager port with the access that needs it. |
| `axi_riscv_atomics_env_cov` | Samples the covergroups of the coverage plan from what the monitors of both ports publish. |
| `axi_riscv_atomics_env_cfg` | Settings of the subordinate agent, bus width, number of accesses that the scoreboard must check, coverage enable. |

## Reference model

The predictor keeps a byte memory and one exclusive access monitor per AXI ID.
A byte that no access wrote reads as the default byte of the subordinate agent.
The outcome of an SC follows A7.2.

- A plain read returns OKAY and the memory, a plain write returns OKAY and updates the memory.
- An exclusive read (LR) returns EXOKAY and the memory.
  Its ID then monitors the bytes it read, which replaces what the ID monitored before.
- An exclusive write (SC) succeeds only if its ID monitors the same location with the attributes that A7.2.4 lists.
  It then returns EXOKAY and updates the memory, otherwise it returns OKAY and leaves the memory unchanged.
- A write to monitored bytes ends the monitoring of those bytes for every ID, whichever ID or access kind made it.
  A write to bytes near them may end it too, since a subordinate may monitor up to 128 bytes (A7.2.4), and the model accepts both outcomes for the next SC.
- An AMO returns the old value of its bytes and writes the result of its operation, as the A extension defines it for each opcode, and counts as a write for the monitors.
- The capability forms follow the same rules on their 16 bytes.
- An error response from the manager port reaches the access that caused it.
  The predictor takes the error that the subordinate agent chose for each transaction from the acceptance records the agent publishes.
- The manager port carries the same read for a load or an LR, the same write for a store or a successful SC, a read and then a write for an AMO, and nothing for a failed SC.

When several accesses are in flight, the predictor keeps every history of the accesses that AXI and RVWMO allow and that agrees with all the responses seen so far.
Each response must fit at least one of them.

## Checks

The scoreboard pairs each access completed on the subordinate port with its expectation and checks the B response of a write, and the number of R beats, their responses and their data on the byte lanes that carry data for a read.
It checks that each SC of the testbench strobes its whole word, as an SC of the A extension writes it.
It pairs each transaction on the manager port with the access that needs it and checks its request, which A4.3.1 fixes for these Non-modifiable accesses, and the bytes it writes.
The transaction is not requested before its access is presented on the subordinate port and completes no later than the access, since a Device Non-bufferable access is neither prefetched nor answered before its final destination answers (A4.4.1).
A failed SC therefore never reaches memory, and an AMO writes its result once.
At the end of the test, every access and every transaction on the manager port has been checked, every request accepted there has completed, and the number of accesses of each kind is the one that the test planned.

## Stimulus

The sequences are in `seq_lib/` with their own package, `axi_riscv_atomics_seq_pkg`.
`axi_riscv_atomics_access_seq` sends one access of a RISC-V hart: a load, a store, an LR, an SC or an AMO, with the hart's AXI ID.
`axi_riscv_atomics_main_vseq` picks the accesses of the whole run from the knobs of `axi_riscv_atomics_seq_cfg` and runs them.
Every run starts with an SC of each kind, after its LR, after a store to its word and with no LR, then a load of the word.
LR, SC and AMOs use words that sit in the first doubleword of a 256-byte block of their own, at either half of it for a 4-byte word, so the 128 bytes that a subordinate may monitor for one of them never hold another.
Loads and stores of data use a 4KB page after these blocks, all in the DRAM region of the Mocha memory map.

Each test has its own class.
`axi_riscv_atomics_main_test` randomizes the knobs once and starts the main sequence on the null sequencer.
The other tests narrow the knobs with a derived class of `axi_riscv_atomics_seq_cfg`, which the factory puts in place of the base class.

## Coverage

`axi_riscv_atomics_env_cov` is built when `+en_cov=1` is set, which the DVSim coverage mode does.
It samples the accesses completed on the subordinate port, and the requests and transactions of both ports for the covergroups that count accesses in flight.
The covergroups are those of the coverage plan in the testplan.

## Regressions

The `smoke` regression of `axi_riscv_atomics_sim_cfg.hjson` runs the smoke test.
The nightly regression runs every test, through `hw/top_chip/dv/mocha_sim_cfgs.hjson`.

```sh
dvsim hw/ip/axi_riscv_atomics/dv/axi_riscv_atomics_sim_cfg.hjson -i axi_riscv_atomics_smoke
```
