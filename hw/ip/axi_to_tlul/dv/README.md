<!--
Copyright lowRISC and contributors (COSMIC project).
Licensed under the Apache License, Version 2.0, see LICENSE for details.
SPDX-License-Identifier: Apache-2.0
-->

# AXI to TL-UL converter DV document

## Goals

Verify `axi_to_tlul` as `top_chip_system.sv` instantiates it in front of the TL-UL crossbar (`u_xbar_axi_to_tlul`): 64-bit AXI data with the device-side ID width of the main crossbar, and a 32-bit TL-UL port.
The ROM converter (`u_rom_axi_to_tlul`) has the same parameters and differs only in `instr_type_i`, which the testbench picks for each run.

The testpoints and the coverage plan are in the [testplan](../data/axi_to_tlul_testplan.hjson).

## Specifications

- The [converter specification](../../../../doc/ref/arch.md#axi-to-tl-ul-converter-specification) in the Mocha architecture document.
- AMBA AXI and ACE protocol specification, issue H.c: burst addressing (A3.4.1), write strobes (A3.4.4), responses (A3.4.5), memory types (A4.4) and exclusive accesses (A7.2).
- TL-UL, as the [OpenTitan TL-UL documentation](../../../vendor/lowrisc_ip/ip/tlul/README.md) describes it, with the command and response integrity in `a_user` and `d_user`.

The expected results come from these documents only.
Where the RTL disagrees with them, the test fails and the disagreement is raised as an issue.

## Testbench

![Testbench](doc/tb.svg)

`tb.sv` instantiates the DUT with the parameters of `u_xbar_axi_to_tlul`, wraps its AXI port in an `axi_vip_if` and connects its TL-UL port to a `tl_if`.
A `pins_if` drives `instr_type_i`.
An AXI manager agent drives the AXI port, the way the main crossbar does in the chip.
The OpenTitan TL-UL agent in device mode answers the TL-UL port, the way the TL-UL crossbar does: in request order, after random delays, with random read data and the TL-UL response integrity.
The AXI protocol assertions are bound to the `axi_if`, so the port is checked as a manager and as a subordinate, and their knownness checks are the X checks on the AXI outputs of the DUT.
`tlul_assert` is bound to the TL-UL port of the DUT, which is the host there.

| Component | Role |
|-----------|------|
| `axi_mgr_agent` | Drives the AXI port of the DUT. Its monitor publishes every completed burst. |
| `tl_agent` | Answers the TL-UL port of the DUT, with `axi_to_tlul_device_seq`. Its monitor publishes every request and every completed access. |
| `axi_to_tlul_predictor` | Reference model. Takes each completed burst and publishes the TL-UL accesses that carry its bytes. |
| `axi_to_tlul_scoreboard` | Compares the TL-UL accesses made for each burst with the expected ones, and the responses of the burst with what those accesses returned. |
| `axi_to_tlul_env_cov` | Samples the covergroups of the coverage plan from the completed bursts. |
| `axi_to_tlul_env_cfg` | Settings of the TL-UL agent, interfaces, bus width, number of bursts that the scoreboard must check, coverage enable. |

## Reference model

The predictor applies the converter specification to each burst:

- Each beat carries the bytes that the burst equations of A3.4.1 give it.
- Each 32-bit word that holds bytes of the beat takes one TL-UL access with `a_size` 2 at the address of the word, in the order of the bytes in the burst.
- A read beat reads the word with a `Get` and a full mask.
  A write beat writes the bytes whose `WSTRB` bit is set, with their data, as a `PutFullData` when all four bytes of the word are written and a `PutPartialData` otherwise.
  A word of the beat with no strobe set may take a `PutPartialData` with an empty mask, or no access.
- Every access carries `instr_type_i` in `a_user`, with the command and data integrity of TL-UL.
- A WRAP burst, and a FIXED burst of more than one beat, take no access and get SLVERR.
- An exclusive access gets the response of a normal access, never EXOKAY (A7.2.3).
- A read beat returns the `d_data` of its accesses on its byte lanes.
  A beat, or a write burst, gets SLVERR if one of its accesses returned `d_error`, and OKAY otherwise.

## Checks

The scoreboard takes, for each completed burst, the TL-UL accesses completed since the previous burst it checked.
It checks that they are the expected accesses in order, with the expected address, size, opcode, mask, write data, `instr_type` and integrity, and that the converter made no access beyond them.
It checks that none of them was still waiting for its response when the burst completed, since the converter answers only once its accesses have completed.
It checks the B response of a write, and the response and the data on the active byte lanes of each R beat.
The AXI protocol assertions and the AXI monitor check the IDs and RLAST of the responses, and the scoreboard checks that the item of each read holds all its beats.
When several bursts are in flight, the scoreboard accepts every order of their accesses that AXI allows: in burst order among the reads of one ID and among the writes of one ID, and in any order otherwise.
At the end of the test, every TL-UL access belongs to a burst, none is waiting for its response, no request is waiting for `a_ready`, and the number of bursts checked is the one that the test sent.

## Stimulus

The sequences are in `seq_lib/` with their own package, `axi_to_tlul_seq_pkg`.
`axi_to_tlul_burst_seq` sends one burst picked from the knobs of the run: a read or a write, FIXED, INCR or WRAP, of any size and length the knobs allow, single-beat bursts as CVA6 sends them included, with full or random strobes, on addresses that a 32-bit TL-UL address reaches.
`axi_to_tlul_main_vseq` sets `instr_type_i` for the run and sends the bursts that the knobs of `axi_to_tlul_seq_cfg` ask for.
`axi_to_tlul_device_seq` answers the TL-UL port from the start of the virtual sequence to its end, and returns `d_error` on the share of accesses that the knobs ask for.

Each test has its own class.
`axi_to_tlul_main_test` randomizes the knobs once and starts the main sequence on the null sequencer.
The other tests narrow the knobs with a derived class of `axi_to_tlul_seq_cfg`, which the factory puts in place of the base class.

## Coverage

`axi_to_tlul_env_cov` is built when `+en_cov=1` is set, which the DVSim coverage mode does.
It samples the bursts completed on the AXI port.
The covergroups are those of the coverage plan in the testplan.

## Regressions

The `smoke` regression of `axi_to_tlul_sim_cfg.hjson` runs the smoke test.
The nightly regression runs every test, through `hw/top_chip/dv/mocha_sim_cfgs.hjson`.

```sh
dvsim hw/ip/axi_to_tlul/dv/axi_to_tlul_sim_cfg.hjson -i axi_to_tlul_smoke
```
