# Top Level Verification

The Top Level verification environment is based on the approach used in [OpenTitan](https://github.com/lowRISC/opentitan/tree/master/hw/top_earlgrey/dv) and [Sunburst](https://github.com/lowRISC/sunburst-chip/tree/main/hw/top_chip/dv).

Unlike traditional pure UVM testbenches where UVM Sequences drive all stimulus, this environment is primarily **Software Driven**.
The CPU executes a C program on the DUT, and the UVM environment acts as a reactive testbench, handling checking, monitoring, and providing stimulus only when requested by the software.

## Verification Philosophy

Currently, the top-level approach is focused on **Validation** rather than pure Verification, with a long-term goal of **Co-Verification**.

* **Verification:** Answers *"Are we building the product right?"* (Does the RTL match the specification?).
* **Validation:** Answers *"Are we building the right product?"* (Does the system function correctly in its intended real-world environment?).

The software tests running on the simulated CPU are often "auto-verifying," meaning the C code itself checks if the operation succeeded (e.g., a UART loopback test checking that received data matches sent data).
The UVM environment's role is to facilitate this execution (loading memory, handling clocks) and provide secondary checks.

## AXI Fabric Scoreboard

Independently of what the software checks, **every** test runs a fabric scoreboard over the AXI
crossbar. Passive monitors tap all of the crossbar's ports -- both manager ports (CVA6, the debug
module) and every subordinate port -- and the scoreboard pairs each manager completion with the
transaction that arrived at the subordinate it was addressed to.

What it checks, for each matched pair:

* **Routing**: the transaction reached the port that the address map sends it to. A transaction
  arriving at the wrong port is reported as `SCB_MISROUTE`.
* **Attributes**: address, length, size, burst, lock, cache, prot, qos, region and user. The
  crossbar passes these through unchanged, so any difference is a fault.
* **Payload**: write data and strobes, read data, both responses, and the user fields beat by beat.
  On Mocha `WUSER`/`RUSER` carry the CHERI capability tag, so these are what catch tag corruption.

What it deliberately ignores:

* **The `sim_sw_dv_window` range.** This is a simulation-only sink with no subordinate tap, so
  nothing ever arrives to match against a manager access.
* **Unmapped accesses.** No address rule matches, so the crossbar answers from its own error
  subordinate and the transaction never reaches a tap. CVA6 speculatively fetching past a mapped
  region does this legitimately. The scoreboard only insists that the manager really was given a
  DECERR, and that no subordinate claims to have seen it.

### End-of-test drain

Because manager and subordinate observations arrive at different times, the environment waits for
the scoreboard to drain -- every observed transaction matched on both sides -- before ending the
run phase. Two failures come out of this and are worth recognising:

* **`AXI_DRAIN_TIMEOUT`**: traffic was still in flight when the wait gave up. Usually a hung
  transaction rather than a scoreboard problem.
* **`SCB_NO_COMPARISONS`**: the run ended having compared nothing at all. An empty pair of queues
  is the normal state for most of a run, so "nothing left over" does not by itself mean anything
  was checked. This fires when a test produced no AXI traffic for the scoreboard to see, which
  usually means the taps were not connected rather than that the test is fine.

Leftovers at the end of the run are reported as `SCB_DRAIN_DROP` (a manager request that no
subordinate ever answered) or `SCB_DRAIN_ERROR` (a subordinate response with no manager request).

## Replacing CVA6 with an AXI driver

The `axi_driver_to_cva6_bridge` build mode drives the crossbar's CVA6 host port directly from a UVM AXI Driver instead of from software.
With `+define+SWAP_CVA6_WITH_AXI_DRIVER`, the `tb_cfg` SV config replaces the CVA6 instance with [`axi_driver_to_cva6_bridge`](./common/axi_driver_to_cva6_bridge/axi_driver_to_cva6_bridge.sv), which has the same ports and drives them from an `axi_mgr_agent` on a Manager-mode `axi_vip_if`.
The environment builds that agent only in this build mode; it is null otherwise.
Vseqs drive it through `p_sequencer.cva6_axi_sqr` and clear `do_wait_for_sw_test_done` in `new()`, since no software runs and the test ends when the sequence does.

```bash
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i axi_driver_smoke -t xcelium
```

### Chip register model

`cfg.ral` is a register model of the chip as CVA6 addresses it, with one register block per `xbar_peri` device at the base address that `tl_peri_pkg` gives the device.
Mocha's top has no topgen description to generate it from, so [`top_chip_reg_block`](./env/top_chip_reg_block.svh) builds it the way topgen builds an OpenTitan chip model, from the register packages that ralgen generates for each device.
In this build mode the environment sends the model's frontdoor accesses through the agent's register layer, so `csr_rd`, `csr_wr` and the other `csr_utils_pkg` tasks reach the devices along the path a CVA6 load or store takes.
Each block's backdoor is rooted at the device's instance in `top_chip_system`, so a test can read which instance a frontdoor access reached.
`tl_xbar_smoke` uses both to reach one register in every `xbar_peri` device.

## Simulation Flow

The simulation is orchestrated by `dvsim`, which manages the build and run flow.

### 1. Launching the Simulation
A typical command to launch a test looks like this:

```bash
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke -t xcelium
```

* `top_chip_sim_cfg.hjson`: The configuration file defining the build and run parameters.
* `-i uart_smoke`: Specifies the test case.
  This usually maps to a C program (e.g., `sw/device/tests/uart/smoketest.c`).
* `-t xcelium`: Specifies the simulator target.

### 2. Sequence Selection

The `dvsim` command generates a runtime argument `+UVM_TEST_SEQ=top_chip_dv_base_vseq`.
The UVM execution flow is as follows:

1. The standard `run_test()` is called in `tb.sv`.
2. This invokes `top_chip_dv_base_test::run_test()`.
3. The test extracts the `UVM_TEST_SEQ` plusarg to determine which virtual sequence to execute.

### 3. Software Loading (Backdoor)

Because simulating the CPU boot ROM process is slow, we load the software binary directly into the DUT memory using a **UVM Backdoor**.

1.  **Compilation:** The C program (e.g., `sw/device/tests/uart/smoketest.c`) is compiled into a VMEM file (hex format).
2.  **Argument Passing:** `dvsim` passes the path to this file to the simulator via a runtime switch (plusarg):
    ```text
    +ChipMemSRAM_image_file={path}/uart_smoketest.vmem
    ```
3.  **Loading:**
    * A memory backdoor utility class (`mem_bkdr_util`) is initialized in the Testbench Top (`tb.sv`) pointing to the SRAM instance.
    * During the `load_memories` phase in `top_chip_dv_base_test`, the testbench reads this `+ChipMemSRAM_image_file` argument.
    * It reads the content of the specified VMEM file and writes it directly into the DUT's SRAM, bypassing the slow flash loading or ROM boot process.

## SW-to-DV Communication

To facilitate interactions between the Software and the DV environment, we utilize the **`sim_sram_axi`** module.

For more details, see: [common/sim_sram_axi/README.md](./common/sim_sram_axi/README.md)

### Mechanism

1. **Dedicated crossbar port:** The SW-DV window (`0x2002_0000`, 256 bytes) is a first-class device on the main AXI crossbar inside `top_chip_system`.
   The crossbar routes all accesses to this range out via the `sw_dv_req_o`/`sw_dv_resp_i` port pair, keeping it completely separate from the rest-of-chip bus.
   In simulation, `tb.sv` connects `sim_sram_axi_sink` to this port as a plain AXI slave.
   On FPGA, `chip_mocha_genesys2` connects the same port to its hardware ID logic.
2. **Binding:** In `tb.sv`, we `bind` verification interfaces (`sw_test_status_if` and `sw_logger_if`) to this module.

### Use Cases

* **Test Status:** The SW writes Pass/Fail status to `SW_DV_TEST_STATUS_ADDR`.
  The `sw_test_status_if` detects this and signals the UVM environment to terminate the simulation.
* **Logging:** The SW uses the `DV_LOG_INFO` / `DV_LOG_WARNING` / `DV_LOG_ERROR` / `DV_LOG_FATAL` macros (defined in `sw/device/lib/test_framework/dv_log.h`) to emit log messages.
  Each call allocates a static `log_fields_t` struct (severity, file, line, argument count, format string) in the `.logs.fields` ELF section, then writes its address followed by any variadic arguments to `SW_DV_LOG_ADDR`.
  At build time, `util/build_sw_collateral_for_sim.py` invokes `extract_sw_logs.py` on the firmware ELF to produce a `<name>.logs.txt` database mapping each struct address to its decoded fields.
  At simulation time, `sw_logger_if` intercepts the write, looks up the struct address in the database, substitutes the arguments into the format string, and prints the fully formatted message to the simulation log.
  This bypasses the slowness of the UART peripheral and requires no string formatting on the CPU.

## Verilator testbench

`verilator/top_chip_verilator.sv` is a second, non-UVM top over the same DUT, driven by the DPI models in `hw/vendor/lowrisc_ip/dv/verilator` rather than by UVM agents.
It is what the software CI runs: `nix run .#ci -- verilator-test` builds the model and the software, then runs every `sim_verilator` ctest.

The two tops share the SW-DV window, so a software test that talks to the testbench behaves the same in both:

| | UVM (`tb/tb.sv`) | Verilator (`verilator/top_chip_verilator.sv`) |
|---|---|---|
| Window offsets | `sw_dv_pkg` | `sw_dv_pkg` |
| `hw_id` | `HwIdSimUvm` | `HwIdSimVerilator` |
| Test status | `sw_test_status_if` bound to `sim_sram_axi_if` | the same interface, instantiated rather than bound |
| SW log | `sw_logger_if` bound to `sim_sram_axi_if` | `sw_dv_log_dpi` plus the C++ decoder in `verilator/sw_dv_dpi.cc` |
| Window checks | `AddrUpperBitsZero_A`, `DataUpperBitsZero_A`, `DataLowWordStrobed_A` in `sim_sram_axi_if` | none, `prim_assert` macros are empty under Verilator |
| Verdict | `uvm_error`/`uvm_fatal` fail the test | a failing verdict aborts the run, and a `DV_LOG_ERROR` makes it exit non-zero |

`bind` is not used in the Verilator top because Verilator segfaults on a bound interface when tracing is enabled (verilator#3951), so the monitors are instantiated and wired by hand.

The log decoder needs the firmware ELF, which the runner passes with `-E`; it reads the `log_fields_t` entries out of `.logs.fields` directly and needs no `.logs.txt` database.
It understands the plain rv64 and the CHERI purecap layouts, resolving the `file` and `format` capabilities of a purecap image through `__cap_relocs`.

A `DV_LOG_ERROR` or `DV_LOG_FATAL` fails the run, so a software test can report a problem through the log alone and still be caught by CI.
A failing test status already aborted the run before this change, because `sw_test_status_if` reports it with `$error` and Verilator turns that into a `$stop`.
What CI was missing is the output: `util/verilator_runner.sh` used to send stdout to `/dev/null`, so a failing test gave nothing to look at.
It no longer does, and ctest prints the output of failing tests only.

The peripheral models are not the same on both sides, and here Verilator is ahead: it drives JTAG (`jtagdpi`), the SPI device (`spidpi`), an SD card on the SPI host (`spidevicedpi`) and an AS621x temperature sensor on I2C (`i2cdpi`), where the UVM top still ties SPI and JTAG off.

## Simulation commands

### Run Simulations with `dvsim`
The `dvsim` command is used to build and run simulations, and also to manage regressions.
All simulation configurations are defined in HJSON files, which specify the DUT, test cases, and simulation arguments.
There are individual HJSON files for each IP block, as well as for the top-level (called `top_chip_sim_cfg.hjson`).
Another HJSON file called `mocha_sim_cfgs.hjson` aggregates all the individual test configurations for the various IPs and the top-level.
Here are some command examples:

```bash
# Run the top-level SW based UART smoke test
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke
# Run the top-level SW based smoke regression
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i smoke
# Run the same top-level SW based smoke regression but from the aggregated Mocha config file
dvsim hw/top_chip/dv/mocha_sim_cfgs.hjson --select-cfgs top_mocha_sim -i smoke
# Run the block-level UART smoke regression from the aggregated Mocha config file
dvsim hw/top_chip/dv/mocha_sim_cfgs.hjson --select-cfgs uart -i smoke
```

### Specify simulation options
#### DVSIM options
You can also specify additional simulation and simulator options from `dvsim`.
To know which options are available, you can run:
```bash
dvsim --help
```

The following are some examples of how to specify additional options:
```bash
# Run with a specific seed for reproducibility
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke -fs 123456789
# Run with a specific simulator (e.g., Xcelium)
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke -t xcelium
# Run simulation in interactive mode (opens the simulator GUI and enable interactive debugging)
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke -gd
# Change the default UVM verbosity level to UVM_DEBUG
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke -v d
```

#### Control UVM reporting and logging with plusargs

The UVM environment supports several runtime switches that can be passed to the simulator as plusargs to control the reporting and logging behavior.
See [uvm_cmdline_processor.svh](https://verificationacademy.com/verification-methodology-reference/uvm/docs_1.2/html/files/base/uvm_cmdline_processor-svh.html#uvm_cmdline_processor) for more details.
These plusargs can be specified from the DVSim command in the `run_opts` field of the test configuration in the HJSON file, or passed directly from the command line using the `--run-opts` flag.

Also, we have implemented a custom plusargs called `+max_quit_count` and `+test_timeout_ns` that can be used to control when the simulation should terminate.
Underneath the hood, these plusargs are calling the methods `uvm_report_server::set_max_quit_count()` and `uvm_root::set_timeout()` respectively.

Example usage:
```bash
# Limit the number of UVM_ERROR messages to 10
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke --run-opts "+max_quit_count=10"
# Set simulation timeout to 10,000 ns
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke --run-opts "+test_timeout_ns=10000"
```

`+do_uart_tx_log=1` logs each line SW prints on the console UART under the `UART_TRACE` ID, from the point SW reports that it is in the test.
The UART and ROM controller smoke tests set it in their `run_opts`, because their SW reports a mismatch with `uprintf`.
Pass it with `--run-opts` to read what another SW test prints.
It takes effect in any vseq whose `body()` calls `super.body()`.
The simulation stops when SW reports a failure, so the last characters SW queued in the UART may not appear.
