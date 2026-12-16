<!--
Copyright lowRISC and contributors (COSMIC project).
Licensed under the Apache License, Version 2.0, see LICENSE for details.
SPDX-License-Identifier: Apache-2.0
-->

# Mailbox DV document

This document is the block-level verification strategy for the mailbox.
It describes the testbench architecture, the origin of each component, the stimulus, the coverage model and the checking, and how to run the tests.
The [testplan][testplan section] holds the testpoints and the [vPlan][vplan section] holds the features to verify with their coverage, so neither is restated here.

## Goals

- Verify `axi_mailbox`, the PULP `axi_lite_mailbox` behind an AXI4 to AXI4-Lite converter on each port, with the parameters of the top that instantiates it, through dynamic simulation with a UVM testbench.
- Run the tests of the [testplan][testplan section] towards closing the [vPlan][vplan section] items and code coverage on the block and its sub-modules.
- Take every expected result from the specification, and report each place where the specification is silent or the RTL disagrees with it.
- Build the environment so that a top-level testbench reuses it to observe the mailbox, and runs its sequences through the top's buses.

No formal testbench is planned.

## Current status

This document is the specification of the complete DV environment, not a record of its current state.
Parts of it are not in the tree yet.
The stage reached and its checklist are recorded under [Verification sign-offs][sign-offs] on the [mailbox page].
The stages and their checklists are defined in [stages.md][verification stages].

## Design features

The block is `axi_mailbox`, which puts a PULP `axi_to_axi_lite` converter in front of each port of the PULP `axi_lite_mailbox`.
Both come from the PULP AXI repository.
The mailbox [specification] and the [mailbox page], which gives the parameters and patches of this instance, describe the design, and this document does not restate them.
The converter has no specification of its own, so its ports are held to the AMBA AXI specification, issue H.c.
Four facts shape the testbench:

- Two AXI4 subordinate ports expose the same registers, each at its own base address, `top_pkg::MailboxBase` and `top_pkg::MailboxExtBaseAddr`, on a 64-bit data bus.
  The main port has the ID width of a crossbar device port and the external port that of a host port.
  `axi_mailbox` brings out the `irq_o` bit of each port as `main_irq_o` and `ext_irq_o`.
- Each converter splits bursts into single transfers, answers atomic operations itself without passing them on, and returns each response with the ID of its request.
  A single transfer crosses it with no register stage, so each of its handshakes on a port is also its handshake at the mailbox.
- Each of the two FIFOs, of depth `MailboxDepth`, carries the words written to MBOXW on one port to MBOXR on the other.
- The register logic is hand-written in the RTL.
  [`mailbox.hjson`][mailbox.hjson] describes the same registers from the specification and only generates the register model.

## Specification gaps

The specification leaves some results open and disagrees with the RTL on others.
[#755] lists them, one numbered item each, and their decisions go on the [mailbox page].
Once an item is decided, the predictor follows the decision.
Until then:

- Where the specification and the RTL disagree, the predictor follows the specification, so a test that reaches the item fails.
- Where the specification is silent, the predictor takes the result of the RTL, because its model needs one to stay in step with the design.
  The vPlan counts no coverage for that result, so nothing is signed off on the RTL alone.

The code that depends on an item carries `TODO(#755)` with its number.

## Out of scope

- The integration of the block in a system: the interconnect in front of its ports and the routing of its interrupts.
  The top-level testplan covers them.
- The sub-modules on their own, the converters included.
  `fifo_v3`, `spill_register` and `addr_decode` resolve to the lowRISC wrappers in `hw/ip/common_cells`, and they are verified here through the ports of `axi_mailbox`.

## Testbench architecture

The environment is plain UVM.
It drives and observes the ports with the [AXI agent] and builds everything else on `uvm_pkg` classes.
The register model comes from [`ralgen`][ralgen], whose `dv_base_reg` classes extend `uvm_reg`.
The text and the class names call port 0 `main` and port 1 `ext`, after their roles in the top: port 0 is reached from the system interconnect and port 1 is the external port.

### Block diagram

![Mailbox block-level testbench][tb diagram]

Each box carries its origin, with the meaning given in the [component table].

### Verification components

The components come from four sources:

- **Reuse**: taken as it is.
- **Reuse and extend**: a shared component, extended for every environment that uses it.
- **Build**: written for this environment.
- **Generated**: produced at build time from a description in this tree.

The last column says which components a passive environment keeps, as when it runs inside a top-level testbench.

| Component | Origin | Location | Kept in passive mode |
| :---- | :---- | :---- | :---- |
| `mailbox_base_test`, the tests derived from it and their knob classes | Build | `tests/` | No |
| `mailbox_seq_cfg`, the stimulus knobs, randomized once per run | Build | `seq_lib/` | No |
| `mailbox_seq_item`, one message: its direction, length, words and how both ends wait | Build | `seq_lib/` | No |
| Steps of a port, `mailbox_sender_seq` and `mailbox_receiver_seq` | Build | `seq_lib/` | No |
| Virtual sequences and test sequences | Build | `seq_lib/` | No |
| `mailbox_env` and `mailbox_env_cfg` | Build | `env/` | Yes |
| `mailbox_if`, the interfaces of one mailbox | Build | `env/` | Yes |
| `mailbox_bound_if`, bound by `mailbox_bind` into each `axi_mailbox`, which carries the request and response structures of both ports and their interrupts | Build | `env/` | Yes |
| `mailbox_predictor`, with its model `mailbox_state` | Build | `env/` | Yes |
| `mailbox_scoreboard` | Build | `env/` | Yes |
| `mailbox_env_cov`, the functional coverage model | Build | `env/` | Yes |
| `axi_mgr_agent`, one per port, extended with random AWVALID, WVALID and ARVALID delays, and with a monitor that publishes each write with its data at the later of its AW and W handshakes and reports a W beat left with no AW | Reuse and extend | [`hw/ip/dv/axi_agent`][axi agent] | Monitor only, as `axi_agent` |
| `axi_mgr_protocol_sva_if` and `axi_sub_protocol_sva_if`, bound into every `axi_if`, extended with cover properties | Reuse and extend | `hw/ip/dv/axi_agent/sva` | Yes |
| `clk_rst_if` | Reuse | [`common_ifs`][common_ifs] | No |
| `dv_report_server` and the `dv_utils` macros | Reuse | [`dv_utils`][dv_utils] | Macros only |
| `csr_excl_item` | Reuse | `dv_base_reg` | Yes |
| Register model, `mailbox_ral_pkg` | Generated | `ralgen` from [`mailbox.hjson`][mailbox.hjson] | Yes |

### Top level testbench

`tb/tb.sv` instantiates:

- `clk_rst_if`, the single clock and reset, published in `uvm_config_db` as `clk_rst_vif`.
- The DUT `axi_mailbox` as `dut`, with the parameters of the instance in the top: `MailboxDepth` from `mailbox_env_pkg` as `Depth`, the `top_pkg` AXI widths and types, and the two `top_pkg` base addresses.
- `mailbox_if`, published as `mailbox_vif`, through which the active environment drives and observes the DUT.

`mailbox_if` gathers the ports of one mailbox: one `axi_if` per port, with the ID width of that port, the `irq_o` bit of each port, and the clock and reset.
It has no parameter, so the active and the passive environments take the same virtual interface type.
One interface per mailbox keeps the environment reusable at top level, where the same interface observes the mailbox of the top.

`mailbox_sim_cfg.hjson` lists the bind modules in `sim_tops`:

- `axi_mgr_protocol_bind` and `axi_sub_protocol_bind` from the AXI agent bind the protocol checkers into every `axi_if`.
- `mailbox_bind` binds `mailbox_bound_if` into every instance of `axi_mailbox`.

`mailbox_bound_if` carries the request and response structures of both ports and the two interrupts of the mailbox it is bound into.
It holds no `axi_if`, since the protocol binds cannot reach an interface inside a bound instance.
A testbench that observes a mailbox passively instantiates its own `mailbox_if`, with its `axi_if`s in `Monitor` mode, and fills it from the `mailbox_bound_if` of that mailbox.
Nothing drives that `mailbox_if`, so an environment connected to it only observes the mailbox.
`tb.sv` does so for the shadow environment described in [Reuse at top level][reuse section], and a top-level testbench does the same for its mailbox.

### Environment configuration

The test creates `mailbox_env_cfg`, fills it, and hands it to the environment before `build_phase`.
It holds:

- `mailbox_vif`, and `clk_rst_vif` in active mode.
- `ral[NumPorts]`, one register block per port at the base address of that port, built and locked by `initialize()`.
- `is_active`, which sets whether the environment is active or passive, and with it the kind of agent on each port.
- `en_scb`, which enables the comparisons of the scoreboard, and `en_scb_eot_chk`, which enables its end-of-test checks, independently of `en_scb`.
- `en_cov`, set by `+en_cov=1`, which the DVSim `cov` mode passes.
  The environment builds the coverage model only when it is set.
- `zero_delays`, set by `+zero_delays=1`, which turns every channel delay off.
- `irq_latency_cycles`, the [interrupt latency limit][interrupt output].
- The minimum number of MBOXR words, and of the other checks a test targets, that the scoreboard must see before the test can pass.

The knobs of the stimulus are not part of the environment configuration.
They sit in `mailbox_seq_cfg`, which the test creates and hands to the sequence it runs.

### AXI agents

In active mode, each port has one [`axi_mgr_agent`][axi agent].
`mailbox_env` runs `run_layered_register_vseq()` on both, so the default map of each register block sends its accesses through the register layering sequencer and `axi_reg_adapter` of the agent of its port.
The adapter sends each register access as one full-width transfer with a random ID and the strobes of the register.
In passive mode, each port has one `axi_agent`, which only observes.
In both modes, the monitor of each agent feeds the predictor.

`mailbox_base_vseq` holds the `axi_mgr_sequencer` of each agent, which the test sets with `init_vseq()`.
A sequence sends single transfers on it with `axi_single_write_seq` and `axi_single_read_seq` for the accesses that the register model cannot express: partial strobes, addresses with no register, and reads and writes against the access type of a register.

Channel timing is random on all five channels of both ports:

- The agent already randomizes how long BREADY and RREADY stay low after their valid, through `axi_response_accept_item`.
- The agent is extended with random delays before AWVALID, WVALID and ARVALID, and with W sent ahead of AW.
- `zero_delays` forces every delay to 0.

### UVM RAL model

`ralgen` generates `mailbox_ral_pkg` from [`mailbox.hjson`][mailbox.hjson] at build time.
The same `mailbox_reg_block` is built twice, as `cfg.ral[PortMain]` and `cfg.ral[PortExt]`.

Auto-prediction is off.
The predictor writes WIRQT, RIRQT and IRQEN, the R/W registers that only the port changes, into the register model of the port, after each write answered OKAY.
The WIRQT and RIRQT clamp applies to the whole written value, which a 2-bit field cannot express.

STATUS, ERROR, IRQS and IRQP are volatile, so the register model compares them only in `mailbox_csr_hw_reset`, and only the scoreboard checks the reads of them against the predictor.
MBOXW, MBOXR and CTRL carry the tag `excl:CsrAllTests:CsrExclAll` in the description, which `ralgen` turns into a `csr_excl_item` entry, and the CSR sequences leave them out.

### Global types and methods

`mailbox_env_pkg` holds what the testbench and the environment share: `MailboxDepth`, which `tb.sv` passes to the DUT as `Depth`, `NumPorts`, the port enumeration `mailbox_port_e` with `PortMain` and `PortExt` and their names, and `mailbox_clamp_threshold()`, the threshold clamp of the specification.

## Stimulus strategy

All stimulus goes through the two AXI agents, as register accesses through the register model of each port or as single transfers on the sequencer of its agent.
There is no firmware at block level.

### Test sequences

All the sequences live in `seq_lib/`, next to `env/` and `tests/`, in the package `mailbox_seq_pkg`.
That package depends on the environment and not the other way round, so a top-level testbench that only reuses the passive environment compiles no sequence.
Each test is a class in `tests/`, derived from `mailbox_base_test`, which stops with a fatal error if a test entry runs it on its own.
Each test creates its virtual sequence and gives it its handles into the environment with `init_vseq()`, so the environment has no virtual sequencer.
`mailbox_base_test` also installs `dv_report_server`, which DVSim reads for the verdict, and sets a 10 ms watchdog that `+test_timeout_ns` overrides.

The sequences come in layers, from the lowest:

- **Steps**: one sequence per operation on one port, following the functions of the [software driver][mailbox driver]: write a word to MBOXW, read a word from MBOXR, read STATUS, set the thresholds, set the interrupt enables, wait for the interrupt of the port, acknowledge interrupts, read ERROR, and flush a FIFO through CTRL.
  The caller hands a step the register map of the port it runs on, and the `mailbox_if` whose `irq_o` the interrupt wait watches, so the same steps serve both ports.
- **Transactions**: `mailbox_sender_seq` calls the steps to send one message through a port, word by word, waiting for room by polling STATUS or by retrying a write answered SLVERR.
  `mailbox_receiver_seq` calls the steps to receive one message on the other port, waiting for words on the read threshold interrupt or by polling STATUS, and acknowledges the interrupts it used.
  It polls STATUS when the words still to come cannot take the read FIFO above RIRQT, and when a wait for the interrupt reaches its time limit, since the interrupt enables can change while it waits.
- **Scenarios**: `mailbox_main_vseq` runs a sender on one port and a receiver on the other for each message, at the same time, so that they meet only through the mailbox.
  Messages flow in both directions at once, and a receiver can answer a message with one of its own, as a request and its response.
  Alongside them it changes the thresholds and the interrupt enables, reads IRQS and ERROR, makes write and read errors, flushes FIFOs, resets the DUT in the middle of traffic, and makes the accesses that the register model cannot express.
- **Test sequences**: a directed scenario that one test runs, such as a CSR test, is a sequence too, so that a reset can stop it.

The steps and the transactions only access the mailbox through a register model.
A top-level testbench can therefore run them through its own buses, as described in [Reuse at top level][reuse section].
Each step is a separate sequence, so that the caller can stop a step between two accesses and land a flush or a reset there.
Apart from the CSR sequences, which compare what they read with the register model, no sequence checks the mailbox behaviour: the scoreboard does.

`mailbox_seq_cfg` holds the knobs of a run: the number of messages and their lengths, the share of messages in each direction and in both at once, the share of replies, how senders wait for room and receivers for words, the thresholds and interrupt enables and how often they change, the weights of flushes, resets, read and write errors and ERROR reads, the weights of the accesses outside the register model, and the AXI delays.
`mailbox_main_test` creates it through the factory, randomizes it once and hands it to `mailbox_main_vseq`, which plans every message, a `mailbox_seq_item`, from it before it starts.
`mailbox_seq_item` keeps only the constraints that make a message legal.

`mailbox_main_test` runs `mailbox_main_vseq` with `mailbox_seq_cfg` as it is.
Each other functional test of the [testplan], apart from the CSR, stress-all and shadow tests, derives from it with a class that overrides `mailbox_seq_cfg`.
That class narrows some knobs to reach a corner more often, and can widen a knob beyond the range of `mailbox_main`, such as the number of messages.

`mailbox_csr_base_vseq` picks the registers each CSR test may access, by field access type and by exclusion tag, and the four CSR sequences extend it.
They are built on `uvm_reg` and `uvm_reg_single_bit_bash_seq`, which keeps `csr_utils_pkg` and its global state out of the environment, and unlike the other sequences they compare what they read with the register model.

`mailbox_stress_all` runs the functional sequences back to back, each with the knob class of a functional test picked at random, and `mailbox_stress_all_with_rand_reset` adds random resets.
The outer sequence resets the DUT once, and each child scenario skips the reset that `mailbox_base_vseq` otherwise applies when it starts, so the registers and FIFOs carry over from one scenario to the next.
Every sequence stops cleanly at a reset and its caller starts it again, so the resets can land anywhere.

### Test list strategy

The [testplan] is the authority for the list of tests and their description.

Randomized:

- The knobs of a run, then each message from them.
- The words, the length and the direction of each message, and whether messages flow both ways at once.
- How each sender waits for room and each receiver for words.
- WIRQT and RIRQT, including values that clamp and values with reserved bits set, and IRQEN, and when they change.
- When interrupts are acknowledged, FIFOs flushed, the DUT reset and ERROR read, relative to the traffic.
- The read and write errors, the accesses outside the register model, and when they happen.
- The delays on all five channels of both ports, and the clock cycle at which each reset hits.

Directed:

- The CSR tests, apart from their register order and values.

Stage split:

- V1 covers the nominal path and the registers: `mailbox_smoke` and the four CSR tests, with the scoreboard and the assertions on.
- V2 covers every other testpoint but the random-reset stress, among them the main sequence with its default knobs, the reset in the middle of traffic, `mailbox_stress_all` and the passive environment, and functional and code coverage to the vPlan goals.
- V3 adds `mailbox_stress_all_with_rand_reset`, and closes coverage to 100% with reviewed exclusions, with every seed passing.

## Coverage

The [vPlan][vplan section] is the authority for the coverage expected.
Each vPlan feature links to its evidence: a covergroup or cover property, a code coverage metric, an assertion, or a test result.
DVSim merges the coverage of a regression and DVPlan back-annotates the results onto the vPlan.

### Functional coverage

`mailbox_env_cov` holds the mailbox covergroups.
It samples them from what the predictor publishes, each access on both ports with the model values it saw and each reset, and from each change of `irq_o` that the scoreboard observes, with the IRQP bits that the predictor gives for it.
Neither the sequences nor the scoreboard sample coverage, so the coverage measures what the mailbox saw, and it works the same in passive mode.
The covergroups sample whether or not the checks pass: a run that fails does not count.
When `en_scb` is clear, nothing checks what the covergroups would count, so they do not sample.
The vPlan maps each covergroup to the features it covers.

The cover properties of the protocol checkers cover, on each port, the order in which AWVALID and WVALID rise (AWVALID first, WVALID first, or both in one cycle), each valid held while its ready is low, and back-to-back transfers on each channel.
The CSR test results cover the register offsets from each base address and the reset values.

### Code coverage

DVSim collects code coverage with `--cov`, and the `nightly` regression enables it.
The default Xcelium configuration selects `axi_mailbox` and every module below it, the converters included, with toggle coverage on the ports of `axi_mailbox` only.
The targets are those of the stages: 90% of each metric at V2 and 100% at V3.

Exclusions sit in `cov/`, listed in `mailbox_sim_cfg.hjson`, and each one carries a written justification and is reviewed.
They cover what the instance cannot reach, such as `test_i` tied to 0.

## Self-checking strategy

Four mechanisms check the design:

1. The scoreboard compares the response of every access on both ports, every value read in an OKAY response and `irq_o` with what the predictor expects.
2. The register models check register values in the CSR tests, through `mirror()` with `UVM_CHECK`.
3. Assertions check the AXI4 protocol on both ports and known values on every output.
4. End-of-test checks catch accesses left unanswered and tests that checked too little.

### Predictor

`mailbox_predictor` is the reference model of the mailbox, kept apart from the comparisons.
It receives the traffic of both ports through analysis implementation ports (`uvm_analysis_imp`) connected to the AXI monitors: each request at its handshake, each write with its data at the later of its AW and W handshakes, each completed access, whose response the monitor matches to its request by ID, and each reset from the reset monitor of the main port, since both ports share one reset.
It never takes anything from a sequence or a driver.

`mailbox_state` holds the state of the design, from the specification:

- The words in each FIFO, in order, each one known by the MBOXW write that put it there.
- For each port, WIRQT, RIRQT, ERROR, IRQS and IRQEN.
  STATUS and IRQP are derived from these.

The effects it applies:

- MBOXW pushes a word.
  On a full FIFO it answers SLVERR and sets ERROR.WRITE_ERR and IRQS.EIRQ on the writing port.
- MBOXR pops a word.
  On an empty FIFO it answers SLVERR and sets ERROR.READ_ERR and IRQS.EIRQ on the reading port.
- A read of ERROR returns its value and clears it.
- WIRQT and RIRQT take the written value, clamped, and IRQEN takes the written value.
- IRQS.WTIRQ and IRQS.RTIRQ are set whenever the matching STATUS threshold flag is set, one clock cycle after it as the RTL does (`TODO(#755)`), and every IRQS bit clears when 1 is written to it.
- A CTRL write empties the FIFOs its bits name.
- A reset returns every FIFO and register to its reset state, and drops every access in flight.

A read takes effect at its AR handshake, and a write at the handshake of its AW and its W, whichever comes last (`TODO(#755)`).
At each clock edge, the predictor evaluates the accesses of both ports that take effect there against the same state, and commits their effects together.
When an access and an event that changes what it reads take effect on the same clock edge, the access sees the value from before the event, and the predictor expects the same.
When two updates of the same state take effect on the same edge, such as a push and a flush of the same FIFO, an error and the acknowledgement of IRQS.EIRQ, or a threshold still reached while its interrupt is acknowledged, the predictor follows the RTL until #755 decides (`TODO(#755)`).

From these, it predicts:

- The response of every access, and the value of every read answered OKAY, with reserved bits read as 0.
  Each MBOXR word is the word of the MBOXW write at the head of its FIFO.
- WIRQT, RIRQT and IRQEN, in the register model of the port, in the time step of the response of the write, before the sequence that made the write can read the mirror.
- The value of `irq_o` on each port, the OR of its IRQP bits.

The data that the DUT returns never enters the model, since the check of that response would then compare the DUT with itself.
The predictor applies the rules of [Specification gaps][spec gaps] wherever the specification leaves a result open, for example the response to an address with no register or what a write with partial strobes does.

### Scoreboard

`mailbox_scoreboard` extends `uvm_scoreboard` and takes what `mailbox_predictor` publishes: each completed access with its expected response and read data, each reset, and the expected value of `irq_o`.
It compares the response and the read data of each access, together, with the prediction, and `irq_o` with the predicted value.
`en_scb` turns the comparisons off, while the predictor keeps running, so that the register models stay in step for the sequences that read them.

### Interrupt output

The scoreboard samples `irq_o` through `mailbox_if` at every clock edge.
Each change of the predicted value of a bit opens a window that ends `irq_latency_cycles` after the response of the access that caused it, and a later change of the predicted value replaces the window.
Within the window the bit may hold its old or its new value, and when the window ends it must equal the predicted value.
Outside a window it must equal the predicted value at every edge.
A reset closes every window, and the test does not end before the last window has closed.
The specification gives no latency, so `irq_latency_cycles` is a testbench limit (`TODO(#755)`).
A failure of this check is classified from the waves before it is called a design bug.

### Assertions

- The RTL carries known-value assertions on the interrupts and on the response signals of both ports, with the B and R payloads gated on their valid.
- `axi_sub_protocol_sva_if` checks the subordinate obligations of the AMBA AXI specification, issue H.c, on each port: each valid held with its payload steady until its handshake, a response only for an outstanding request with its ID, RLAST on the last beat of each read, and EXOKAY only for an exclusive access.
- `axi_mgr_protocol_sva_if` checks the manager obligations on the same ports, so a fault in the agent fails as well.

Both are bound into every `axi_if`, so they also check the ports in passive mode and run in every test.

### End-of-test checks

At the end of the test the scoreboard reports:

- An access still waiting for its response, and a W beat with no AW, which the AXI monitor reports.
- An MBOXR word that matches no write.
- A test that checked fewer MBOXR words, or fewer of the other checks it targets, than its configuration asks for, the words that a flush or a reset discarded counting as planned.

`en_scb_eot_chk` turns the last check into a message at `UVM_LOW` for a test that has to end in the middle of a message, and names the knob in it, since a warning fails the test.
The other checks stay on.

## Reuse at top level

The environment is built to run passive inside a top-level testbench:

- One passive `mailbox_env` brings the predictor, the scoreboard and the coverage into the top.
  It runs on a `mailbox_if` that the top-level testbench instantiates and fills from the `mailbox_bound_if` of the mailbox, with its `axi_if`s in `Monitor` mode, so nothing drives the ports of the mailbox.
  Its AXI monitors observe the AXI4 ports of `axi_mailbox`, and the protocol checkers check them.
- The top-level testbench compiles the assertion cores of this testbench and elaborates `mailbox_bind` and the protocol binds once, through its simulation tops or its configuration.
  It hands the environment that `mailbox_if`, owns the report server and sets `en_cov`.
- In passive mode no component raises an objection, and the scoreboard drops the minimum counts, which only a block test plans, and keeps its other end-of-test checks: a top-level test ends with the mailbox idle.
- The steps, `mailbox_sender_seq` and `mailbox_receiver_seq` run on the external port.
  The top-level testbench connects an AXI manager agent to that port and maps the register block of the external port of the passive environment on the register layering of that agent.
  The predictor stays the only one to update that register block, and the steps watch the `irq_o` of the external port through that `mailbox_if`.
  A knob class derived from `mailbox_seq_cfg` keeps the messages few and short.
- On the main port, the software test plays the other end through the [software driver][mailbox driver].
- The accesses outside the register model, the AXI delays and the resets in the middle of traffic stay at block level.

The block testbench checks the passive mode itself.
With `+en_shadow_env=1`, `mailbox_base_test` also builds a second `mailbox_env`, passive and without coverage, on the passive `mailbox_if` that `tb.sv` fills from `mailbox_bound_if`, as a top-level testbench does.
`mailbox_smoke_shadow` is `mailbox_smoke` with `+en_shadow_env=1`, and no other test builds the shadow environment.
At the end of that test, the shadow scoreboard must have checked as many accesses and MBOXR words on each port as the active one.

## Tools

| Tool | Role | Version |
| :---- | :---- | :---- |
| Xcelium | Simulator | Pinned in [`tool_data.json`][tool_data.json] |
| DVSim | Build, run, regressions and coverage reports | Pinned in [`uv.lock`][uv.lock] |
| DVPlan | vPlan authoring and back-annotation of results | |

## Building and running tests

Simulations are built and run with [DVSim], from the simulation configuration `mailbox_sim_cfg.hjson`.
DVSim is in the nix shell of the repository, which finds Xcelium through the site EDA configuration that `$LOWRISC_EDA_CONFIG` names.
`nix develop` opens it, and this runs a single command in it from the repository root:

```console
nix run .#baremetal -- <command>
```

Run the smoke test:

```console
dvsim hw/ip/mailbox/dv/mailbox_sim_cfg.hjson -i mailbox_smoke
```

Run all the tests, or all of them with coverage:

```console
dvsim hw/ip/mailbox/dv/mailbox_sim_cfg.hjson -i all
dvsim hw/ip/mailbox/dv/mailbox_sim_cfg.hjson -i nightly
```

### Regressions

- `smoke`: `mailbox_smoke`.
- `all`: every test, each on the `reseed` count `mailbox_sim_cfg.hjson` gives it.
- `all_once`: every test once.
- `nightly`: the runs of `all`, with coverage.

The nightly regression of the project runs every test.

## File tree

```
hw/ip/mailbox/
  data/                       Register description, testplan and vPlan.
  dv/
    mailbox_sim_cfg.hjson     DVSim simulation configuration.
    mailbox_sim.core          FuseSoC core for the sim target.
    doc/                      Block diagram.
    cov/                      Code coverage exclusions, each with its justification.
    tb/                       Testbench top: DUT, clock and reset, mailbox_if.
    tests/                    Test classes and their knob classes.
    env/                      Environment, configuration, mailbox_if, mailbox_bound_if and mailbox_bind,
                              predictor and its model, scoreboard and coverage.
    seq_lib/                  Sequences of every layer, in mailbox_seq_pkg.
```

## Testplan

The [testplan] holds the simulation testpoints and the stage of each.
A testpoint lists its tests once they exist in `mailbox_sim_cfg.hjson`.

## Verification plan

The [vPlan] holds the features to verify, grouped by where each is measured, with the requirement each one traces to.
Each feature links to its evidence: functional coverage, code coverage, assertions, test results, or a manual review where nothing can be measured.
It also gives the stage of each feature.

[testplan section]: #testplan
[vplan section]: #verification-plan
[reuse section]: #reuse-at-top-level
[spec gaps]: #specification-gaps
[interrupt output]: #interrupt-output
[component table]: #verification-components
[sign-offs]: ../../../../doc/proj/mailbox.md#verification-sign-offs
[verification stages]: ../../../../doc/proj/stages.md#hardware-ip-block-verification-stages
[specification]: ../../../vendor/pulp_axi/doc/axi_lite_mailbox.md
[mailbox page]: ../../../../doc/proj/mailbox.md
[mailbox driver]: ../../../../sw/device/lib/hal/mailbox.h
[mailbox.hjson]: ../data/mailbox.hjson
[#755]: https://github.com/lowRISC/mocha/issues/755
[axi agent]: ../../dv/axi_agent/README.md
[ralgen]: ../../../vendor/lowrisc_ip/dv/tools/ralgen/README.md
[tb diagram]: doc/tb.svg
[common_ifs]: ../../../vendor/lowrisc_ip/dv/sv/common_ifs/README.md
[dv_utils]: ../../../vendor/lowrisc_ip/dv/sv/dv_utils/README.md
[tool_data.json]: ../../../../tool_data.json
[uv.lock]: ../../../../uv.lock
[dvsim]: https://github.com/lowRISC/dvsim
[testplan]: ../data/mailbox_testplan.hjson
[vplan]: ../data/mailbox_vplan.hjson
