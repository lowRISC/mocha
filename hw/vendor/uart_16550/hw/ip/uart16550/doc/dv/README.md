# UART16550 DV document

This document is the block-level verification strategy for the UART 16550 wrapper.
It describes the testbench architecture, the origin of each component, the stimulus, the coverage model and the checking, and how to run the tests.
The [testplan][testplan section] holds the testpoints, so they are not restated here.

## Goals

- Verify the `uart16550` wrapper, the OpenTitan UART core behind the register translator `uart16550_translate`, through its 16550 register map and its serial pins, with a UVM testbench in dynamic simulation.
- Run the tests of the [testplan][testplan section] towards closing code and functional coverage on the wrapper.
- Take every expected result from the specifications, and report each place where they are silent or the RTL disagrees with them.

No formal testbench is planned.

## Current status

This document is the specification of the complete DV environment, not a record of its current state.
Parts of it are not in the tree yet.
The stages and their checklists are those of the [Mocha stages documentation][stages].

## Design features

These documents describe the design, and this document does not restate them:

- The TI PC16550D datasheet, SNLS378C: the registers and the serial character.
- The wrapper documentation: [`README.md`][block doc] for the supported features and the functional differences, and [`doc/registers.md`][registers] for the register map and the difference of each register from the datasheet.
- The [OpenTitan UART documentation][ot uart], for the core inside the wrapper.

The expected results come from these documents only.
Where the RTL disagrees with them, the test fails and the disagreement is raised as an issue.

## Out of scope

- The OpenTitan UART core on its own.
  OpenTitan verifies it, and here it is verified through the wrapper ports.
- The features that the wrapper documentation lists as not implemented: the TL-UL request integrity check, `PutPartialData`, request sizes other than 2, and RACL.
- The integration of the wrapper in a top.
  The top-level testplans cover it.

## Testbench architecture

The environment is plain UVM.
It reuses three OpenTitan agents, the TL-UL agent on the register port, the UART agent on the serial pins and the alert agent on the `fatal_fault` alert, and the common OpenTitan CSR sequences.
It builds everything else on `uvm_pkg` classes.

### Block diagram

```mermaid
flowchart LR
  Test[Test] --> VSeq[Virtual sequences]
  VSeq --> RAL[Register models and common CSR sequences]
  RAL --> FD[Register frontdoor]
  FD --> TL[TL-UL access]
  VSeq --> TL
  TL --> Host[TL-UL agent]
  VSeq --> UART[UART agent]
  Host <--> DUT[uart16550]
  UART <--> DUT
  Alert[Alert agent] <--> DUT
  DUT --> Intr[Interrupt pins]
  Host -->|Completed accesses| Predictor
  Predictor -->|Expectations| Scoreboard
  UART -->|Transmitted and received characters| Scoreboard
  UART -->|Received characters| Predictor
  Intr --> Scoreboard
  Host --> Cov[Coverage]
  Predictor --> Cov
  UART --> Cov
```

### Verification components

The components come from three sources:

- **Reuse**: taken as it is.
- **Reuse and extend**: a shared component, extended for every environment that uses it.
- **Build**: written for this environment.

The last column says which components a passive environment keeps, as when it runs inside a top-level testbench.

| Component | Origin | Location | Kept in passive mode |
| :---- | :---- | :---- | :---- |
| `uart16550_base_test`, the tests derived from it and their knob classes | Build | `dv/tests/` | No |
| `uart16550_seq_cfg`, the stimulus knobs | Build | `dv/seq_lib/` | No |
| `uart16550_base_vseq`, `uart16550_main_vseq`, `uart16550_csr_banking_vseq` and the CSR virtual sequences | Build | `dv/seq_lib/` | No |
| `uart16550_virtual_sequencer` | Build | `dv/env/` | No |
| `uart16550_tl_access` and `uart16550_reg_frontdoor`, which send the register accesses of all sequences through the TL-UL agent one at a time | Build | `dv/env/` | No |
| The register models of the main, divisor latch and write-only views | Build, generated | `dv/ral/` | No |
| `uart16550_env` and `uart16550_env_cfg` | Build | `dv/env/` | Yes |
| `uart16550_predictor` | Build | `dv/env/` | Yes |
| `uart16550_scoreboard` | Build | `dv/env/` | Yes |
| `uart16550_env_cov`, the functional coverage model | Build | `dv/env/` | Yes |
| `tl_agent`, `uart_agent` and the alert agent, with their interfaces | Reuse | [OpenTitan DV libraries][ot dv] | Monitor only |
| The common CSR sequences of `csr_utils` | Reuse | [OpenTitan DV libraries][ot dv] | No |
| `tlul_assert`, bound by `uart16550_bind` | Reuse | OpenTitan `tlul` | Yes |
| `clk_rst_if` and `pins_if` | Reuse | [OpenTitan DV libraries][ot dv] | Yes |
| `dv_report_server` and the `dv_utils` macros | Reuse | [OpenTitan DV libraries][ot dv] | Macros only |

### Top level testbench

`tb.sv` instantiates:

- `clk_rst_if`, the single clock and reset.
- The DUT `uart16550` as `dut`, with its default parameters and the default RACL policies.
- `tl_if` on the register port, `uart_if` on the serial pins and the alert interface on `fatal_fault`.
- A `pins_if` on the interrupt outputs, which the environment samples.

`tb.sv` also checks that the serial output is known out of reset, and that `tx_watermark` and `tx_done`, which the wrapper never enables, stay low.
`uart16550_sim_cfg.hjson` compiles `uart16550_bind` through `sim_tops`, which binds `tlul_assert` to the register port as a device.

### Environment configuration

`uart16550_env_cfg` holds:

- The clock and reset interface, and the interface of the interrupt outputs.
- The configurations of the three agents.
- The three register models, which the sequences use and the predictor does not.
- `expected_tx` and `expected_rx`, the exact number of characters that the scoreboard must check in each direction, and the end-of-test checks that a test asks for, which the test sets so that a run cannot pass without checks.
- `set_passive()`, which turns the three agents passive.
- `en_cov`, which `+en_cov=1` sets.

The knobs of the stimulus are not part of the environment configuration.
They sit in `uart16550_seq_cfg`, which the virtual sequence creates through the factory.

### Agents and models

The TL-UL agent is the host of the register port.
Its monitor publishes each completed access with its request.

The UART agent is the remote end of the serial line, at the baud rate the wrapper fixes: 1 Mbaud at a 50 MHz clock.
It sends characters on the receive pin, with a random glitch at the start of each bit, and its monitor publishes each character on either pin.
It also sends the characters with a parity or framing error and the breaks that the receive error tests need.

The alert agent stands for the alert handler.
It answers `fatal_fault` with the receiver of the alert protocol, sends ping requests, and its monitor publishes each alert, ping response and protocol error.

## Stimulus strategy

### Test sequences

All the sequences live in `dv/seq_lib/`, in the package `uart16550_seq_pkg`.
That package depends on the environment and not the other way round, so a top-level testbench that only reuses the passive environment compiles no sequence of this block.
The sequences come in layers, from the lowest:

- **Register accesses**: `uart16550_tl_access` sends one TL-UL access and waits for its response, since the wrapper handles one request at a time.
  `uart16550_reg_frontdoor` puts the register models on it, so the common CSR sequences and the directed accesses share one path.
  The TL-UL error test sends its misaligned accesses with a sequence of its own on the TL-UL agent, and expects their error responses.
- **Scenarios**: `uart16550_main_vseq` sets the line from the knobs, then transmits and receives characters, polling LSR or answering the interrupts.
  The CSR virtual sequences run the common OpenTitan CSR sequences on the main view and on the divisor latch view, with DLAB set for each.
  `uart16550_csr_banking_vseq` makes the directed accesses to the registers that share an address.

The common CSR sequences leave out the fields whose writes have side effects the register models do not hold: the writes that reach THR and FCR through RBR and IIR, DLAB, which switches the view, and the break control bit, which drives the serial output low.
The CSR tests other than the reset test also leave out the THR empty interrupt enable, loopback and FIFO enable, which change the status registers.
The banking, line configuration and interrupt tests cover them.

`uart16550_seq_cfg` holds the knobs of a run: the number of characters in each direction and their values, the parity, the receive trigger level, the interrupt enables, and polling or interrupts.
Each test has its own class.
A test narrows the knobs with a derived class of `uart16550_seq_cfg`, which the factory puts in place of the base class.

### Test list strategy

The [testplan] is the authority for the list of tests.

Randomized:

- The characters in each direction, the line configuration, the receive trigger level and the interrupt enables.
- The glitches of the UART agent on the receive pin, and the errors and breaks it sends.
- When a reset hits the traffic.

Directed:

- The characters of the smoke test.
- The accesses of the banking test.

Stage split:

- V1 covers the nominal path and the registers: the smoke test and the CSR tests, with the scoreboard and the assertions on.
- V2 covers every other testpoint, and functional and code coverage to their goals.
- V3 closes coverage to 100% with reviewed exclusions, with every seed passing.

## Coverage

### Functional coverage

`uart16550_env_cov` is built when `+en_cov=1` is set, which the DVSim coverage mode does.
It samples the predictor and the monitors only, so it works the same in passive mode.
Its covergroups are the functional coverage plan of the block:

- `reg_access_cg`: each register offset, read and written, which reaches the register of that direction, and offsets 0x0 and 0x4 in each DLAB view. An access with `a_mask[0]` clear counts apart.
- `line_cfg_cg`: parity disabled, even and odd, break, and loopback, for the characters transmitted and received.
- `fifo_cg`: each receive trigger level, the resets of each FIFO, a write to a full transmit FIFO and a character received into a full receive FIFO.
- `intr_cg`: each interrupt enable of IER with each identification that IIR reads, and each interrupt output that the wrapper can raise.
- `lsr_err_cg`: OE, PE, FE and BI, alone and together, at the LSR read that reports them.
- `char_cg`: the values of the characters transmitted and received, with the all-zero and all-one characters.

### Code coverage

DVSim collects code coverage with `--cov`.
The targets are those of the stages: 90% of each metric at V2 and 100% at V3.
Exclusions of the block carry a written justification and are reviewed.

## Self-checking strategy

Three mechanisms check the design:

1. The scoreboard compares each register read, each character on the serial pins and the interrupt outputs with what the predictor expects.
2. Assertions check the TL-UL protocol on the register port, and known values on the serial output.
3. End-of-test checks catch characters left unchecked and tests that checked too little.

### Predictor

`uart16550_predictor` is the reference model of the wrapper, kept apart from the mirrors of the register models that the common CSR sequences update.
It takes each completed access from the TL-UL monitor, never from a sequence, and the received characters from the UART monitor.
It keeps the registers of both views, DLAB, the two FIFOs, the line status and the pending interrupts.

- A write with `a_mask[0]` clear changes no register, and a read with it clear returns 0 and pops nothing.
- An access with a nonzero `a_address[1:0]` returns an error.
- A write to THR queues a character, and a write to a full transmit FIFO is dropped.
- A read of RBR pops the receive FIFO, and returns 0 when it is empty.
- A character with a parity or framing error is not pushed into the receive FIFO, and a character received into a full receive FIFO sets OE.
- LCR reads 8 bits, one stop bit and no stick parity whatever is written, and EPS resets to 1.
- LSR follows section 8.6.3 with the wrapper differences, and a read of LSR clears OE, PE, FE and BI.
- IIR gives the highest pending interrupt in the priority order of the datasheet, with received data available above the receive FIFO timeout, and a read of IIR does not clear the THR empty interrupt.
- MSR reads 0 outside loopback, and the modem control bits of MCR in loopback.
- DLL and DLM keep their values and reset to 0.

### Scoreboard

`uart16550_scoreboard` checks each register read against the predictor.
It pairs each character that the transmit FIFO accepts, and that no reset of the FIFO drops, with a character on the serial output, in order, with the parity of the line configuration.
It pairs each received character that the receive FIFO keeps with the read of RBR that returns it.
At each read of LSR it checks the data ready, error, THR empty and transmitter empty bits against the characters in flight.
A transmitter that has started a character keeps it: a reset of the transmit FIFO drops only the characters queued behind it.
It checks the interrupt outputs against the interrupts that the predictor holds pending and enabled.
A reset cancels the characters and expectations in flight.

The environment also checks the alert: `fatal_fault` stays idle after its initialization, except in the alert tests, and the agent reports any ping response that is not acknowledged and any protocol error.

### Assertions

- `tlul_assert` checks the TL-UL protocol on the register port, with the DUT as the device.
- `tb.sv` checks that the serial output is known out of reset, and that the two interrupts the wrapper never enables stay low.
- The OpenTitan core carries its own known-output assertions.

All of them run in every test.

### End-of-test checks

At the end of the test the scoreboard and the environment report:

- A character that the transmit FIFO accepted and that never reached the serial output, and a character that the receive FIFO kept and that no read of RBR returned.
- A test whose number of characters in each direction differs from the one it planned.
- A line status that is not idle at the end of a test that asks for it.
- An alert receiver that did not initialize after reset, or an alert event left unchecked.

## Reuse at top level

The environment is built to run passive inside a top-level testbench:

- The top-level testbench creates the configuration without calling `initialize()`, so no register model is built, and calls `cfg.set_passive()` before it builds the environment, so the three agents keep only their monitors and no virtual sequencer or frontdoor is built.
- It supplies the clock and reset, TL-UL, UART, alert and interrupt interfaces, and drives them itself.
  It can share the TL-UL interface of another environment, and gives the UART and alert monitors interfaces of their own.
  The UART monitor generates its own sampling clocks.
  The receive pin is copied procedurally, for example `always @(src.uart_rx) tap.uart_rx = src.uart_rx;`, since a continuous assignment conflicts with the clocking block of the UART interface in Xcelium.
- It adds `uart16550_bind` to its `sim_tops`, owns the report server and sets `en_cov`.
- The expected character counts stay unset, since only a block test knows them.
- The sequences stay at block level: in a top, the processor and the UART on the pins drive the wrapper.

## Tools

| Tool | Role | Version |
| :---- | :---- | :---- |
| Xcelium | Simulator | 24.03 |
| DVSim | Build, run, regressions and coverage reports | Pinned in [`uv.lock`][uv.lock] |
| FuseSoC | Build system of the cores | Pinned in [`tool_data.json`][tool_data.json] |

## Building and running tests

Simulations are built and run with [DVSim], through the Mocha batch configuration, from the repository root.
Mocha uses the OpenTitan dependencies pinned in `hw/vendor/lowrisc_ip.lock.hjson`.

Run the smoke test, the CSR tests, or the nightly regression:

```sh
dvsim hw/top_chip/dv/mocha_sim_cfgs.hjson --select-cfgs uart16550 -i smoke
dvsim hw/top_chip/dv/mocha_sim_cfgs.hjson --select-cfgs uart16550 -i csr
dvsim hw/top_chip/dv/mocha_sim_cfgs.hjson --select-cfgs uart16550 -i nightly --cov
```

Use `--scratch-root <directory outside the repository>` for the build outputs, `--fixed-seed <seed>` to rerun a seed and `--waves shm` to dump waves.
Check `SVSEED set from command line` in each Xcelium log for the seed of the run.
A pass needs the `TEST PASSED CHECKS` report of the test and a successful DVSim status.

### Regressions

- `smoke`: `uart16550_smoke`.
- `csr`: the five CSR tests.
- `nightly`: ten seeds of `uart16550_smoke` and each CSR test once, with coverage when `--cov` is given.

## File tree

```
hw/ip/uart16550/
  data/                         Register descriptions and the testplan.
  doc/dv/                       This document.
  dv/
    uart16550_sim_cfg.hjson     DVSim simulation configuration.
    uart16550_sim.core          FuseSoC core for the sim target.
    tb/                         Testbench top and the bind of the TL-UL assertions.
    tests/                      Test classes and their knob classes.
    env/                        Environment, configuration, predictor, scoreboard and coverage.
    seq_lib/                    Sequences, in uart16550_seq_pkg.
    ral/                        Register models of the three views, generated by util/artefacts.py.
```

## Testplan

The [testplan] holds the simulation testpoints and the stage of each.
A testpoint lists its tests once they exist in `uart16550_sim_cfg.hjson`.

[testplan section]: #testplan
[testplan]: ../../data/uart16550_testplan.hjson
[block doc]: ../../README.md
[registers]: ../registers.md
[ot uart]: https://opentitan.org/book/hw/ip/uart/index.html
[ot dv]: ../../../../../vendor/opentitan/dv/sv
[stages]: https://github.com/lowRISC/mocha/blob/main/doc/proj/stages.md
[uv.lock]: ../../../../../uv.lock
[tool_data.json]: ../../../../../tool_data.json
[dvsim]: https://github.com/lowRISC/dvsim
