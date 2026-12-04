<!--
Copyright lowRISC and contributors (COSMIC project).
Licensed under the Apache License, Version 2.0, see LICENSE for details.
SPDX-License-Identifier: Apache-2.0
-->

# Mailbox DV document

This document is the block-level verification strategy for the Mocha mailbox.
It describes the testbench architecture, the origin of each component, the stimulus, the coverage model and the checking, and how to run the tests.
The [testplan][testplan section] holds the testpoints and the [vPlan][vplan section] holds the features to verify with their coverage, so neither is restated here.

## Goals

- Verify the mailbox as Mocha instantiates it, through dynamic simulation with a UVM testbench.
- Run the tests of the [testplan][testplan section] towards closing the [vPlan][vplan section] items and code coverage on the block and its sub-modules.
- Take every expected result from the specification, and report each place where the specification is silent or the RTL disagrees with it.
- Build the environment so that the top-level testbench reuses it to observe the mailbox, and runs its sequences through the top's buses.

No formal testbench is planned.

## Current status

This document is the specification of the complete DV environment, not a record of its current state.
Parts of it are not in the tree yet.
The stage reached and its checklist are recorded under [Verification sign-offs][sign-offs] on the Mocha mailbox page.
The stages and their checklists are defined in [stages.md][verification stages].

## Design features

The block is the PULP `axi_lite_mailbox`, vendored with the PULP AXI repository.
Its [specification] and the [Mocha mailbox page][mailbox page], which gives the Mocha parameters and patches, are authoritative.
What follows is the subset that shapes this testbench.

- Two AXI4-Lite subordinate ports expose the same ten registers, each port at its own base address.
  In Mocha, port 0 is reached from the main crossbar at `top_pkg::MailboxBase` and port 1 is the external port at `top_pkg::MailboxExtBaseAddr`.
  The data bus is 64 bits wide, so the registers are 8 bytes apart.
- Two FIFOs of depth `MailboxDepth`, which is 3 in Mocha.
  A word written to MBOXW on one port is read from MBOXR on the other.
- A write to a full FIFO or a read from an empty one answers SLVERR and sets a bit in ERROR, which clears on read.
- STATUS gives each port the EMPTY and FULL flags and the two threshold comparisons.
  WIRQT sets the threshold for the FIFO the port writes and RIRQT for the one it reads.
  A threshold of `MailboxDepth` or more is clamped to `MailboxDepth - 1`.
- IRQS holds sticky interrupt status, cleared by writing 1.
  IRQEN enables each source and IRQP is IRQS AND IRQEN.
  Each port drives one bit of `irq_o`, level-sensitive and active high.
- CTRL flushes either FIFO from either port.
- Both ports share one clock and one asynchronous active-low reset, and `test_i` is tied to 0.

The register logic is hand-written in the RTL.
[`mailbox.hjson`][mailbox.hjson] describes the same registers from the specification, for the Mocha parameters, and only generates the register model.

## Specification gaps

The testbench takes every expected result from the specification, so the specification must be complete, clear and consistent enough to predict every result without reading the RTL.
Each place where it is not has an issue, and the code that depends on that place carries a TODO with the issue number:

- Where the specification and the RTL disagree, the predictor follows the specification, and the test fails until the issue is decided.
  For example the specification answers a read of MBOXW with SLVERR, and the RTL with OKAY.
- Where the specification is silent or contradicts itself, the predictor takes the behaviour of the RTL until the issue is decided, and the vPlan counts no coverage for that place.

The decision of each issue is recorded on the [Mocha mailbox page][mailbox page], and the predictor or the RTL is aligned with it.
[#755] lists the places found so far, one numbered item each.

## Out of scope

- The integration of the block in a system: the interconnect and any protocol converters in front of its ports, and the routing of `irq_o`.
  The top-level testplan covers them.
- The sub-modules on their own.
  `fifo_v3`, `spill_register` and `addr_decode` resolve to the lowRISC wrappers in `hw/ip/common_cells`, and they are verified here through the mailbox ports.

## Testbench architecture

The environment is plain UVM.
It drives and observes the ports with the [AXI agent] and builds everything else on `uvm_pkg` classes.
The register model comes from [`ralgen`][ralgen], whose `dv_base_reg` classes extend `uvm_reg`.
The text and the class names call the ports by their role in Mocha: `main` for port 0, which the main crossbar reaches, and `ext` for port 1, the external port.

### Block diagram

![Mailbox block-level testbench][tb diagram]

### Verification components

The components come from four sources:

- **Reuse**: taken as it is.
- **Reuse and extend**: a shared component, extended for every environment that uses it.
- **Build**: written for this environment.
- **Generated**: produced at build time from a description in this tree.

The last column says which components a passive environment keeps, as when it runs inside the top-level testbench.

| Component | Origin | Location | Kept in passive mode |
| :---- | :---- | :---- | :---- |
| `mailbox_base_test`, the tests derived from it and their knob classes | Build | `tests/` | No |
| `mailbox_seq_cfg`, the stimulus knobs, randomized once per run | Build | `seq_lib/` | No |
| `mailbox_seq_item`, one message: its direction, length, words and how both ends wait | Build | `seq_lib/` | No |
| Steps of a port, `mailbox_sender_seq` and `mailbox_receiver_seq` | Build | `seq_lib/` | No |
| Virtual sequences and test sequences | Build | `seq_lib/` | No |
| `mailbox_env`, `mailbox_env_cfg` | Build | `env/` | Yes |
| `mailbox_virtual_sequencer` | Build | `env/` | No |
| `mailbox_if`, the interfaces of one mailbox | Build | `env/` | Yes |
| `mailbox_bound_if`, bound by `mailbox_bind` into each `axi_lite_mailbox`, with a passive `mailbox_if` on its ports | Build | `env/` | Yes |
| `mailbox_predictor`, with its model `mailbox_state` | Build | `env/` | Yes |
| `mailbox_scoreboard` | Build | `env/` | Yes |
| `mailbox_env_cov`, the functional coverage model | Build | `env/` | Yes |
| `axi_mgr_agent`, one per port | Reuse and extend | [`hw/ip/dv/axi_agent`][axi agent] | Monitor only, as `axi_agent` |
| `axi_mgr_protocol_sva_if` and `axi_sub_protocol_sva_if`, bound into every `axi_if` | Reuse and extend | `hw/ip/dv/axi_agent/sva` | Yes |
| `clk_rst_if` | Reuse | [`common_ifs`][common_ifs] | No |
| `dv_report_server` and the `dv_utils` macros | Reuse | [`dv_utils`][dv_utils] | Macros only |
| `csr_excl_item` | Reuse | `dv_base_reg` | Yes |
| Register model, `mailbox_ral_pkg` | Generated | `ralgen` from [`mailbox.hjson`][mailbox.hjson] | Yes |

### Top level testbench

`tb/tb.sv` instantiates:

- `clk_rst_if`, the single clock and reset, published in `uvm_config_db` as `clk_rst_vif`.
- The DUT `axi_lite_mailbox` as `dut`, with the parameters of the `top_chip_system` instance: `MailboxDepth` from `mailbox_env_pkg`, the `top_pkg` AXI widths and types, and the two `top_pkg` base addresses.
- `mailbox_if`, published as `mailbox_vif`, through which the active environment drives and observes the DUT.

`mailbox_if` gathers the ports of one mailbox: one `axi_if` per port, in AXI4-Lite mode, `irq_o`, and the clock and reset.
It has no parameter, so the active and the passive environments take the same virtual interface type.
`tb.sv` connects it to the DUT so that the AXI agents drive the DUT's ports through it.
It ties the fields that the DUT's AXI4-Lite ports do not carry to the values of a single full-width transfer: ID and USER 0, and RLAST 1.
One interface per mailbox keeps the environment reusable at top level, where the same interface observes the mailbox of `top_chip_system`.

`mailbox_sim_cfg.hjson` lists the bind modules in `sim_tops`:

- `axi_mgr_protocol_bind` and `axi_sub_protocol_bind` from the AXI agent bind the protocol checkers into every `axi_if`.
- `mailbox_bind` binds `mailbox_bound_if` into every instance of `axi_lite_mailbox`.

`mailbox_bound_if` holds a second `mailbox_if`, whose `axi_if`s are in `Monitor` mode.
It takes the request and response structs of both ports from the mailbox it is bound into, with their types from the parameters of that mailbox, and fills every signal of the `mailbox_if` from them.
The fields that AXI4-Lite does not carry take the values of a single full-width transfer: ID and USER 0, AxLEN 0, AxSIZE of the data width, AxBURST INCR, and WLAST and RLAST 1.
Nothing drives this second `mailbox_if`, so an environment connected to it only observes the mailbox.
The shadow environment described in [Reuse at top level][reuse section] runs on it.
The top-level testbench gets the same interface in its mailbox from the same bind.

### Environment configuration

The test creates `mailbox_env_cfg`, fills it, and hands it to the environment before `build_phase`.
It holds:

- `mailbox_vif`, and `clk_rst_vif` in active mode.
  The block testbench publishes both in `uvm_config_db`.
- `ral[NumPorts]`, one register block per port at that port's base address, built and locked by `initialize()`.
- `is_active`, which sets whether the environment is active or passive.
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
`mailbox_env` runs `run_layered_register_vseq()` on both, so the default map of each register block sends its accesses through the register layering sequencer and `axi_reg_adapter` of that port's agent.
On AXI4-Lite the adapter sends full-width transfers with the register's strobes.
In passive mode, each port has one `axi_agent`, which only observes.
In both modes, the monitor of each agent feeds the predictor.

`m_vsqr` holds each agent's `axi_mgr_sequencer`.
A sequence sends single transfers on it with `axi_single_write_seq` and `axi_single_read_seq` for the accesses the register model cannot express: partial strobes, addresses with no register, and reads and writes against a register's access type.

Channel timing is random on all five channels of both ports:

- The agent already randomizes how long BREADY and RREADY stay low after their valid, through `axi_response_accept_item`.
- The agent is extended with random delays before AWVALID, WVALID and ARVALID, and with W sent ahead of AW.
  The extension lives in the shared agent, so other environments get it too.
- `zero_delays` forces every delay to 0.

### UVM RAL model

`ralgen` generates `mailbox_ral_pkg` from [`mailbox.hjson`][mailbox.hjson] at build time.
The same `mailbox_reg_block` is built twice, as `cfg.ral[PortMain]` and `cfg.ral[PortExt]`.

Auto-prediction is off.
The predictor writes each R/W field it predicts into the register model of its port.
So an access answered SLVERR leaves the mirror unchanged, and the WIRQT and RIRQT clamp applies to the whole written word, which a 2-bit field cannot express.

STATUS, ERROR, IRQS and IRQP are volatile, so the register model compares them only in `mailbox_csr_hw_reset`.
The scoreboard checks every read of them against the predictor.

MBOXW, MBOXR and CTRL carry the tag `excl:CsrAllTests:CsrExclAll` in the description.
`ralgen` turns it into a `csr_excl_item` entry on the register block, and the CSR sequences leave those registers out.

### Global types and methods

`mailbox_env_pkg` holds what the testbench and the environment share:

```systemverilog
parameter int unsigned MailboxDepth = 3;
parameter int unsigned NumPorts = 2;

typedef enum int unsigned {
  PortMain = 0,
  PortExt  = 1
} mailbox_port_e;

parameter string PortName [NumPorts] = '{"main", "ext"};

function automatic uvm_reg_data_t mailbox_clamp_threshold(uvm_reg_data_t value);
```

`MailboxDepth` comes from the [Mocha mailbox page][mailbox page], and `tb.sv` passes it to the DUT.

## Stimulus strategy

### Test sequences

All the sequences live in `seq_lib/`, next to `env/` and `tests/`, in the package `mailbox_seq_pkg`.
That package depends on the environment and not the other way round, so a top-level testbench that only reuses the passive environment compiles no sequence.
The sequences come in layers, from the lowest:

- **Steps**: one sequence per operation on one port, following the functions of the [Mocha mailbox driver][mailbox driver]: write a word to MBOXW, read a word from MBOXR, read STATUS, set the thresholds, set the interrupt enables, wait for the port's interrupt, acknowledge interrupts, read ERROR, and flush a FIFO through CTRL.
  The caller hands a step the register map of the port it runs on, and the `mailbox_if` whose `irq_o` the interrupt wait watches, so the same steps serve both ports.
  A wait for an interrupt watches `irq_o` or polls IRQP, and reads IRQS to find its source.
- **Transactions**: `mailbox_sender_seq` calls the steps to send one message through a port, word by word, waiting for room by polling STATUS or by retrying a write answered SLVERR.
  `mailbox_receiver_seq` calls the steps to receive one message on the other port, waiting for words on the read threshold interrupt or by polling STATUS, and acknowledges the interrupts it used.
  It polls STATUS when the words still to come cannot take the read FIFO above RIRQT, and when a wait for the interrupt reaches its time limit, since the interrupt enables can change while it waits.
- **Scenarios**: `mailbox_main_vseq` runs a sender on one port and a receiver on the other for each message, at the same time, so that they meet only through the mailbox.
  Messages flow in both directions at once, and a receiver can answer a message with one of its own, as a request and its response.
  Alongside them it changes the thresholds and the interrupt enables, reads IRQS and ERROR, and makes the accesses that the register model cannot express.
  To make write and read errors, it holds a receiver back until its sender has written to a full FIFO, and reads MBOXR on a port whose FIFO is empty.
  To flush a FIFO, it stops the sender and the receiver that use it and writes CTRL from either port, which may land while their last access is in flight, then starts the next message.
  To reset the DUT in the middle of traffic, it stops every sequence, applies the reset, reads every register on both ports apart from MBOXR, and starts sending again.
- **Test sequences**: a directed scenario that one test runs, such as a CSR test, is a sequence too, so that a reset can stop it.

The steps and the transactions only access the mailbox through a register model.
A top-level testbench can therefore run them through its own buses, as described in [Reuse at top level][reuse section].
Each step is a separate sequence, so that the caller can stop a step between two accesses and land a flush or a reset there.
No sequence in `seq_lib/` checks the mailbox behaviour: the scoreboard does.

`mailbox_seq_cfg` holds the knobs of a run: the number of messages and their lengths, the share of messages in each direction and in both at once, the share of replies, how senders wait for room and receivers for words, the thresholds and interrupt enables and how often they change, the weights of flushes, resets, read and write errors and ERROR reads, the weights of accesses against the access type, to addresses with no register and with partial strobes, and the AXI delays.
`mailbox_base_test` creates it through the factory, randomizes it once and hands it to the sequence that the test runs.
`mailbox_seq_item` holds one message and keeps only the constraints that make it legal, and `mailbox_main_vseq` randomizes it from the knobs.

`tests/` only holds test classes and their knob classes.
A test names the sequence it runs and sets the knobs.
`mailbox_main` runs `mailbox_main_vseq` with `mailbox_seq_cfg` as it is.
Each functional test of the [testplan] other than the CSR, stress-all and shadow tests runs `mailbox_main_vseq` too, with a class that overrides `mailbox_seq_cfg`.
That class narrows some knobs to reach a corner more often, and can widen a knob beyond the range of `mailbox_main`, such as the number of messages.
For example, `mailbox_smoke` sends a few short messages each way, with no error, flush, reset or access outside the register model, and `mailbox_request_response` makes every receiver wait on `irq_o` and answer every message.
`mailbox_stress` widens the number of messages, and `mailbox_stress_zero_delays` runs it with every AXI delay at zero.

`mailbox_base_test` also installs `dv_report_server`, which DVSim reads for the verdict, and sets a 10 ms watchdog that `+test_timeout_ns` overrides.

`mailbox_csr_base_vseq` picks the registers each CSR test may access, by field access type and by exclusion tag.
The four CSR tests extend it:

- `mailbox_csr_hw_reset_vseq` reads every register it may access on both ports straight after reset, volatile fields included.
- `mailbox_csr_rw_vseq` writes each R/W register on both ports with directed values, then random ones, and reads it back.
- `mailbox_csr_bit_bash_vseq` runs `uvm_reg_single_bit_bash_seq` on each R/W register.
  The volatile IRQS fields are left out and only its reserved bits are bashed.
- `mailbox_csr_aliasing_vseq` writes one R/W register at a time in random order and reads back every register it may access on both ports after each write.

The four are built on `uvm_reg` and `uvm_reg_single_bit_bash_seq`, which keeps `csr_utils_pkg` and its global state out of the environment.

`mailbox_stress_all` runs the functional sequences back to back, each with the knob class of a functional test picked at random, and `mailbox_stress_all_with_rand_reset` adds random resets.
Every sequence stops cleanly at a reset and its caller starts it again, so the resets can land anywhere.

### Test list strategy

The [testplan] is the authority for the list of tests and their description.

Randomized:

- The knobs of a run, then each message from them.
- The words, the length and the direction of each message, and whether messages flow both ways at once.
- How each sender waits for room and each receiver for words.
- WIRQT and RIRQT, including values that clamp and values with reserved bits set, and IRQEN, and when they change.
- When interrupts are acknowledged, FIFOs flushed, the DUT reset and ERROR read, relative to the traffic.
- The read and write errors, the accesses against the access type, to addresses with no register and with partial strobes, and when they happen.
- The delays on all five channels of both ports, and the clock cycle at which each reset hits.

Directed:

- The CSR tests, apart from their register order and values.

Stage split:

- V1 covers the nominal path and the registers: `mailbox_smoke` and the four CSR tests, with the scoreboard and the assertions on.
- V2 covers every other testpoint, among them `mailbox_main`, the reset in the middle of traffic, `mailbox_stress_all` and the passive environment, and functional and code coverage to the vPlan goals.
- V3 adds `mailbox_stress_all_with_rand_reset`, and closes coverage to 100% with reviewed exclusions, with every seed passing.

## Coverage

The [vPlan][vplan section] is the authority for the coverage expected.
Each vPlan feature links to its evidence: a covergroup or cover property below, a code coverage metric, an assertion, or a test result.
DVSim merges the coverage of a regression and DVPlan back-annotates the results onto the vPlan.

### Functional coverage

`mailbox_env_cov` holds the mailbox covergroups.
It samples them from what the predictor publishes: each access on both ports with the model values it saw, each change of the predicted `irq_o`, and each reset.
Neither the sequences nor the scoreboard sample coverage, so the coverage measures what the mailbox saw, and it works the same in passive mode.
A model value is sampled only when every model state that the predictor keeps agrees on it.
The covergroups sample whether or not the checks pass: a run that fails does not count.
When `en_scb` is clear, nothing checks what the covergroups would count, so they do not sample.

| Covergroup | What it samples | vPlan features |
| :---- | :---- | :---- |
| `fifo_cg`, per FIFO | Each MBOXW and MBOXR access: the FIFO level before it, for each access kind and response | `data_transfer`, `fifo_depth`, `write_full`, `read_empty` |
| `status_cg`, per port | Each STATUS read: every flag at 0 and 1, WFIFOL crossed with WIRQT and the write FIFO level, and RFIFOL crossed with RIRQT and the read FIFO level | `status_empty_full`, `status_threshold_flags` |
| `threshold_cg`, per port and register | Each WIRQT and RIRQT write: each value from 0 to `MailboxDepth`, and a value with reserved bits set | `threshold_registers` |
| `irqs_cg`, per port | Each IRQS bit setting: its source and whether IRQEN enables it, and each IRQS write: which bits it acknowledges and whether they were set | `threshold_irq_status`, `error_irq_status`, `irq_status_without_enable` |
| `irqp_cg`, per port | Each IRQP value, as IRQS crossed with IRQEN bit by bit | `irq_enable_pending` |
| `irq_pin_cg`, per port | Each change of `irq_o`: its direction and the IRQP bits behind it | `irq_level` |
| `error_cg`, per port | Each ERROR read: none, read error, write error or both, and whether an error access overlapped it | `error_clear_on_read` |
| `flush_cg`, per port | Each CTRL write: the bits written, crossed with the level of each FIFO and with whether an access to a flushed FIFO was in flight | `flush`, `flush_during_traffic` |
| `access_cg`, per port | Every access: the register or no register, the direction, full or partial strobes, and the response | `access_type_errors`, `unmapped_access`, `partial_writes` |
| `concurrency_cg` | Each OKAY MBOXW and MBOXR access: whether any access was in flight on the other port while it was, and each OKAY MBOXW or MBOXR there that overlapped it and answered first | `concurrent_bidirectional` |
| `reset_cg` | Each reset: whether accesses were in flight and whether either FIFO held words | `reset_during_traffic` |

The protocol checkers are extended with cover properties on each port: AWVALID before WVALID, WVALID before AWVALID and both in one cycle, each valid held while its ready is low, and back-to-back transfers on each channel.
They answer for `axil_write_handshake` and `axil_read_handshake`, and the assertions of the same interfaces for `axil_protocol`.

The CSR test results cover the register offsets from each base address and the reset values, and the result of `mailbox_request_response` covers the `request_response` scenario.

### Code coverage

DVSim collects code coverage with `--cov`, and the `nightly` regression enables it.
The default Xcelium configuration selects `axi_lite_mailbox` and every module below it, with toggle coverage on the ports of `axi_lite_mailbox` only.
The targets are those of the stages: 90% of each metric at V2 and 100% at V3.

Exclusions sit in `cov/`, listed in `mailbox_sim_cfg.hjson`, and each one carries a written justification and is reviewed.
They cover what the Mocha instance cannot reach, such as `test_i` tied to 0.

## Self-checking strategy

Four mechanisms check the design:

1. The scoreboard compares the response of every access on both ports, every value read and `irq_o` with what the predictor expects.
2. The register models check register values in the CSR tests, through `mirror()` with `UVM_CHECK`.
3. Assertions check the AXI4-Lite protocol on both ports and known values on every output.
4. End-of-test checks catch accesses left unanswered and tests that checked too little.

### Predictor

`mailbox_predictor` is the reference model of the mailbox, kept apart from the comparisons.
It receives the traffic of both ports through analysis implementation ports (`uvm_analysis_imp`) connected to the AXI monitors: each request at its AW or AR handshake, each completed access, and each reset from the reset monitor of the main port, since both ports share one reset.
It never takes anything from a sequence or a driver.

`mailbox_state` holds one possible state of the design, from the specification:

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
- IRQS.WTIRQ and IRQS.RTIRQ are set whenever the matching STATUS threshold flag is set, and every IRQS bit clears when 1 is written to it.
- A CTRL write empties the FIFOs its bits name.
- A reset returns every FIFO and register to its reset state, and drops every access in flight.

From these, it predicts:

- The response of every access, and the value of every read answered OKAY, with reserved bits read as 0.
  Each MBOXR word is the word of the MBOXW write at the head of its FIFO.
  The monitor gives the data of a write with its response, so an MBOXR read that completes first waits for it before it is compared.
- Every R/W field, in the register model of its port.
  Only the port itself writes these fields, so the predictor writes them into the register model in the time step of the write's response, before the sequence that made the write can read the mirror.
- The value of `irq_o` on each port, the OR of its IRQP bits.

The specification does not say when an access takes effect ([#755]).
The predictor takes each access to take effect once, somewhere between its address handshake and its response.
Two accesses that overlap may take effect in either order.
On one port, reads keep their request order and so do writes, since AXI4-Lite has no IDs.
The predictor keeps one model state for each order still possible.
At the clock edge after a response, once every request of that cycle is recorded, it publishes the results that its states allow for that access, each a response with its read data.
It then keeps the states that gave the result the DUT returned.
When none did, the scoreboard reports it and the predictor keeps every state, with the access applied as each state predicts.
A response only selects among the orders that the specification allows, and the data it returns never enters a model, since the check of that response would then compare the DUT with itself.

The predictor applies the rules of [Specification gaps][spec gaps] wherever the specification leaves a result open, for example the response to an address with no register or what a write with partial strobes does.

### Scoreboard

`mailbox_scoreboard` extends `uvm_scoreboard` and holds the predictor.
It compares the response and the read data of each access, together, with the results the predictor allows, and `irq_o` with the values the predictor allows.
`en_scb` turns the comparisons off, while the predictor keeps running, so that the register models stay in step for the sequences that read them.

### Interrupt output

The scoreboard samples `irq_o` through `mailbox_if` at every clock edge.
A bit may change only from the address handshake of an access that can change its predicted value, until `irq_latency_cycles` after the response of that access.
By then it must hold a value that a kept state gives its port, and it must equal the value of every kept state once they agree.
The specification gives no latency, so `irq_latency_cycles` is a testbench limit ([#755]).
A failure of this check is classified from the waves before it is called a design bug.

### Assertions

- The RTL carries known-value assertions on `irq_o` and on the response signals of both ports, with the B and R payloads gated on their valid.
- `axi_sub_protocol_sva_if` checks the subordinate obligations of the AMBA AXI specification, issue H.c, on each port, in its AXI4-Lite mode.
  BVALID and RVALID stay high until their handshake with their payload steady, a B response only answers a write whose AW and W have both completed, and an R response only answers an outstanding read.
  On AXI4-Lite, RLAST is high and no response is EXOKAY.
  Every valid is low during reset, and the handshake and control signals are known outside it.
- `axi_mgr_protocol_sva_if` checks the manager obligations on the same ports, so a fault in the agent fails as well.

Both are bound into every `axi_if`, so they also check the ports in passive mode and run in every test.

### End-of-test checks

At the end of the test the scoreboard reports:

- An access still waiting for its response.
- An MBOXR word that matches no write.
- A test that checked fewer MBOXR words, or fewer of the other checks it targets, than its configuration asks for.

`en_scb_eot_chk` turns these checks off, and the scoreboard then reports what it found as a warning that names the knob.
A top-level test turns them off, since it may end in the middle of a message.

## Reuse at top level

The environment is built to run passive inside the top-level testbench:

- One passive `mailbox_env` brings the predictor, the scoreboard and the coverage into the top.
  The top-level testbench adds `mailbox_bind` to its `sim_tops` and hands the environment, by hierarchical path, the `mailbox_if` inside the `mailbox_bound_if` of the mailbox in `top_chip_system`.
  Its AXI monitors observe the AXI4-Lite ports of the mailbox, behind the converters, and the protocol checkers check them.
  In passive mode no component raises an objection.
- The steps, `mailbox_sender_seq` and `mailbox_receiver_seq` run on the external port.
  The top-level testbench connects an AXI manager agent to that port, and maps the external port's register block of the passive environment on the register layering of that agent.
  The predictor stays the only one to update that register block.
  The steps watch the external port's `irq_o` through the bound `mailbox_if`.
  A knob class derived from `mailbox_seq_cfg` keeps the messages few and short.
- On the main port, the software test plays the other end through the [Mocha mailbox driver][mailbox driver].
- The accesses outside the register model, the AXI delays and the resets in the middle of traffic stay at block level.

The block testbench checks the passive mode itself.
With `+en_shadow_env=1`, `mailbox_base_test` also builds a second `mailbox_env`, passive and without coverage, on the `mailbox_if` inside `mailbox_bound_if`, the interface the top-level testbench uses.
`mailbox_smoke_shadow` is `mailbox_smoke` with `+en_shadow_env=1`, and no other test builds the shadow environment.
At the end of that test, the shadow scoreboard must have checked as many accesses and MBOXR words on each port as the active one.

## Tools

The Xcelium version is pinned in [`tool_data.json`][tool_data.json] at the repository root, and the DVSim version in `uv.lock`.

| Tool | Role |
| :---- | :---- |
| Xcelium | Simulator |
| DVSim | Build, run, regressions and coverage reports |
| DVPlan | vPlan authoring and back-annotation of results |

## Building and running tests

Simulations are built and run with [DVSim], from the simulation configuration `mailbox_sim_cfg.hjson`.
DVSim and the simulators are in the Mocha nix shell.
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

The Mocha batch configuration [`mocha_sim_cfgs.hjson`][mocha_sim_cfgs.hjson] includes the mailbox, so the same regressions run from it:

```console
dvsim hw/top_chip/dv/mocha_sim_cfgs.hjson --select-cfgs mailbox -i smoke
```

### Regressions

- `smoke`: `mailbox_smoke`.
- `stress`: `mailbox_stress` and `mailbox_stress_zero_delays`.
- `all`: every test, each on the `reseed` count `mailbox_sim_cfg.hjson` gives it.
- `all_once`: every test once.
- `nightly`: the runs of `all`, with coverage.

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
[dvsim]: https://github.com/lowRISC/dvsim
[mocha_sim_cfgs.hjson]: ../../../top_chip/dv/mocha_sim_cfgs.hjson
[testplan]: ../data/mailbox_testplan.hjson
[vplan]: ../data/mailbox_vplan.hjson
