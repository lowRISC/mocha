# Mocha top-level DV document

This document is the verification strategy for the Mocha top level, `top_chip_system`.
It covers the testbench and where each of its components comes from, how tests stimulate and check the design, the coverage the top level owns, and the methods and tools beyond the UVM simulation.

The testpoints and the coverage items live in two other files, which this document does not restate.
The [testplan](#testplan) holds the testpoints and the [Verification Plan](#verification-plan) (vPlan) holds the coverage items.
The [top-level chip verification](../../../doc/proj/stages.md#top-level-chip-verification) section of the stages page defines the stages, their sign-off checklists, and what top-level tests cover.

Top-level DV checks what no block-level testbench can see: the pins, the address map of both crossbars, interrupt routing to the CPU, the boot sequence, clock and reset distribution, and the data paths between blocks.
Firmware running on CVA6-CHERI is the primary stimulus, and the testbench models everything outside the chip boundary.

## Out of scope

Of the exclusions the stages page lists under [what top-level tests do not cover](../../../doc/proj/stages.md#what-top-level-tests-do-not-cover), these shape the testbench:

- IP-internal verification.
  Each integrated block closes in its own block-level environment or formal testbench, at the stage the IP floor of the [top-level chip verification](../../../doc/proj/stages.md#top-level-chip-verification) section requires.
  [`mocha_sim_cfgs.hjson`](mocha_sim_cfgs.hjson) groups the block simulation configurations with the top level, and [`top_chip_fpv_ip_cfgs.hjson`](../formal/top_chip_fpv_ip_cfgs.hjson) groups the formal ones.
  The top level checks only the integration around each block.
- Protocol compliance of the peripherals.
  The UART, I2C, SPI and JTAG agents drive and observe the pins to prove that each path is connected, and their protocol coverage stays off.
- Core verification of CVA6-CHERI.
  The top level checks how the core is integrated: its fetches and accesses through the fabric, its traps and interrupts, and its debug access.
  Instruction and capability semantics close at core level.

## Verification evidence

The [design and verification stages](../../../doc/proj/stages.md) page is the authority for the stage reached by the top and by every integrated block.

The nightly dashboard linked from the [repository README](../../../README.md#verification) shows the test pass rates and the coverage of the integrated blocks and of the top level.
Sign-off takes its test results and coverage from the DVSim regression reports.

## Design features

The design is described in the [architecture specification](../../../doc/ref/arch.md), its [block diagram](../../../doc/img/mocha.svg) and its memory map.
`top_pkg` gives the crossbar ports, the base addresses and the bus types.
This section does not restate them, and keeps only the design facts that shape the testbench.

Processor and firmware:

- CVA6-CHERI is the only CPU.
  Every applicable software test runs on it in two builds, a vanilla image and a CHERI image, as the dual firmware mode of the stages page requires.

Boot:

- `rom_ctrl` checks the integrity of the ROM through KMAC after each power-on reset, and `pwrmgr` lets CVA6 fetch from the ROM only once the check has passed.
  KMAC is reached only by `rom_ctrl`, through its application interface.
- The boot ROM looks for a boot slot header at the start of the SRAM and of the DRAM, and jumps to the start of the DRAM when it finds none.
  Holding GPIO pin 8 low requests a bootstrap over the SPI device first.

Interconnect:

- A 64-bit AXI crossbar connects CVA6 and the host port of the debug module to the memories, the mailbox, the device port of the debug module, the AXI ports of the chip and the TileLink crossbar `xbar_peri`.
- `xbar_peri` is a 32-bit TL-UL crossbar that reaches the peripherals and the clock, reset and power managers.
- The AXI USER signals carry the CHERI capability tag, one bit per beat on WUSER and RUSER.
  The SRAM keeps its tags in a separate tag memory, and the tag controller keeps the DRAM tags in a reserved region at the top of the DRAM.
- The DRAM device port of the crossbar goes through `axi_riscv_atomics` and the tag controller before it leaves the chip on `dram_req_o` and `dram_resp_i`, so the DRAM model sees the traffic of the tag controller, with an ID one bit wider.

Clocks, resets and power:

- One clock input, `clk_i`, and one power-on reset input, `rst_ni`.
  `clkmgr` derives the main, IO and always-on clocks from `clk_i`, and `rstmgr` derives the reset of each domain from `rst_ni`.
- `dm_jtag_tck` clocks the JTAG test access port (TAP) of the debug module, and `dm_jtag_trst_n` resets it straight from its pin.
- The main power domain is always powered.
  `power_main_ok_i` gives `pwrmgr` its power good indication, and Mocha ties the clock-valid, wake-up and idle indications of `pwrmgr` off, so low power cannot be entered and the testbench has no power model.

Interrupts and debug:

- Each interrupt-capable peripheral raises one line into the PLIC.
  Source 31, `ethernet_irq_i`, carries the interrupt of the Ethernet controller, which only the FPGA top has.
- `rv_timer` drives the machine timer interrupt of CVA6 directly, outside the PLIC.
- The mailbox raises `mailbox_ext_irq_o`, the interrupt of its external side, towards the manager on its external port.
- `debug_en_i` enables the debug module, and changes only while the chip is held in reset.

Key, rollback counter and test controls:

- `top_port_interface` is a block on the AXI crossbar that gives firmware access to two chip ports.
  Firmware writes the memory encryption key into its `KEY` window, and `key_o` gives that key to the AES engine outside the chip.
  Firmware reads `rollback_counter_i`, the rollback counter backed by OTP, through its `ROLLBACK_COUNTER` window.
- `scan_clk_i`, `scan_rst_ni`, `scanmode_i` and `mbist_en_i` are the design for test (DFT) controls, which switch the chip to scan or memory built-in self-test (BIST) mode.
- The RAM and ROM configuration ports, each `*_ram_cfg_i` with its `*_ram_cfg_rsp_o` response and `rom_cfg_i`, configure the memory macros of CVA6, the tag controller, the SRAM, `i2c`, `spi_device` and `rom_ctrl`.

The chip ports and the component connected to each are listed under [Top level testbench](#top-level-testbench).

## Verification methods

The vPlan names the method that closes each of its items.

| Method | What it covers at top level | Owner |
| :---- | :---- | :---- |
| UVM simulation with firmware on CVA6-CHERI | The integration testpoints of the testplan, in both firmware images where they apply | This environment |
| UVM simulation with an AXI driver in place of CVA6 | The address map, register reachability and backdoor access, with no firmware | This environment |
| Block-level UVM and formal property verification | IP-internal behaviour | The block environments |
| Software tests on the Verilator testbench | The software tests registered on it, in both images, without UVM | The Verilator flow in [`ci/jobs.toml`](../../../ci/jobs.toml) |
| Software tests on the Genesys 2 FPGA | The software tests registered on it, in both images, on the FPGA top | The FPGA flow in [`ci/jobs.toml`](../../../ci/jobs.toml) |

## Testbench architecture

The environment follows the software-driven approach of the [OpenTitan](https://github.com/lowRISC/opentitan/tree/master/hw/top_earlgrey/dv) and [Sunburst](https://github.com/lowRISC/sunburst-chip/tree/main/hw/top_chip/dv) top-level testbenches.
`top_chip_dv_env` extends `uvm_env` directly and builds only the agents, monitors and checkers that the chip ports and the AXI fabric need.

The DUT is `top_chip_system`, instantiated as `dut` in `tb/tb.sv`.
DVSim elaborates the configuration `tb/tb_cfg.sv`, which adds the AXI assertion bind modules as design tops and swaps CVA6 out in the [AXI driver configuration](#axi-driver-in-place-of-cva6).

### Block diagram

![Mocha top-level DV testbench architecture](doc/tb.svg)

The diagram shows every verification component and the chip port it drives or observes.
Its colours give the origin of each box, from the [component table](#verification-components), and a tag under the origin gives its role.
"External model" marks a component that plays a device or a system outside the chip on that port.
"Testbench only" marks a monitor, a checker or a helper that exists only for verification.

### Verification components

The components come from the following sources:

- **Reuse**: taken as it is.
- **Reuse and extend**: adapted from a shared component to cover the Mocha top level.
- **Build**: written for this environment.
- **Generated**: emitted by a generator, so it is regenerated on a design change.
- **Supplied**: comes from outside the DV team.

| Component | Origin | Depends on |
| :---- | :---- | :---- |
| `top_chip_dv_env`, `top_chip_dv_env_cfg` and `top_chip_dv_virtual_sequencer` | Build | None |
| `top_chip_dv_base_test` and `top_chip_dv_base_vseq` | Build | The software to DV signalling of the SW-DV window |
| Passive AXI agents, one per crossbar port apart from the SW-DV window | Reuse | Mocha's [AXI agent](../../ip/dv/axi_agent/README.md) and its `axi_vip_if` wrapper |
| AXI protocol assertions | Reuse | The bind modules of the AXI agent, elaborated through `tb_cfg` |
| AXI fabric scoreboard, `top_chip_dv_axi_scoreboard` | Build | The memory map of the architecture specification |
| AXI manager agent in place of CVA6, with `axi_driver_to_cva6_bridge` | Reuse and extend | `axi_mgr_agent`, and the parameters and ports of the `cva6` instance |
| AXI manager agent on the external mailbox port | Reuse | `axi_mgr_agent` |
| AXI subordinate agent on the rest-of-chip port | Reuse | `axi_sub_agent` and its memory model |
| DRAM model, `sim_dram_wrapper` | Build | PULP `axi_to_mem` and `prim_ram_1p` |
| SW-DV window, `sim_sram_axi_sink` | Reuse and extend | OpenTitan's `sim_sram`, on an AXI port |
| `sw_test_status_if` and `sw_logger_if` | Reuse | The write port of the SW-DV window |
| JTAG agents, with the debug module interface and RISC-V debug layers | Reuse | OpenTitan's `jtag_agent`, `jtag_dmi_agent` and `jtag_riscv_agent`, and the RISC-V debug specification |
| UART agent | Reuse | OpenTitan's `uart_agent` |
| I2C agent | Reuse | OpenTitan's `i2c_agent` |
| SPI agents, one in host mode and one in device mode | Reuse | OpenTitan's `spi_agent` |
| GPIO pin interface | Reuse | `pins_if` |
| Noise source model, `rng` | Reuse | The `hw/ip/rng` model that the FPGA top uses too |
| Pin drivers | Build | `pins_if` |
| `rom_check_if` | Build | The interface between `rom_ctrl` and `pwrmgr` |
| `mem_bkdr_util` and `rom_ctrl_bkdr_util` | Reuse | The memory paths of `chip_hier_macros.svh`, and the `rom_ctrl` scrambling key and nonce of `top_pkg` |
| `clk_rst_if` | Reuse | None |
| Register packages of the `xbar_peri` devices | Generated | ralgen, from the register description of each block |
| Chip register model, `top_chip_reg_block` | Build | Those register packages, and the `xbar_peri` base addresses of `tl_peri_pkg` |
| Top-level functional coverage model, `top_chip_dv_env_cov` | Build | The vPlan |
| Boot ROM and test images | Supplied by the software tree | `sw/`, built by CMake through DVSim |

### Top level testbench

`tb/tb.sv` instantiates everything the environment connects to:

- The DUT, connected port by port as the table below gives.
- One passive `axi_vip_if` on each host and device port of the AXI crossbar, which the AXI protocol assertions check and the [passive AXI agent](#axi-fabric-monitors) of the port observes.
- The DRAM model and the SW-DV window, on the clock and reset of the crossbar.
- The noise source model, on the IO clock and reset that `entropy_src` uses.
- The interfaces of the agents on the pins.
- One memory backdoor instance per entry of `chip_mem_e`.
- `rom_check_if`, on the nets between `rom_ctrl` and `pwrmgr`.
- `sw_test_status_if` and `sw_logger_if`, bound onto the interface of the SW-DV window.

| Chip port | Connected to | Role |
| :---- | :---- | :---- |
| `clk_i`, `rst_ni` | `sys_clk_if` | The one clock and the power-on reset |
| `power_main_ok_i` | [A pin driver](#pin-drivers) | The power good indication of the main domain |
| `gpio_i`, `gpio_o`, `gpio_en_o` | `gpio_pins_if`, a `pins_if` | The devices on the pads, with pull-ups on every pin and each pad resolved from its output enable in `tb.sv` |
| `uart_rx_i`, `uart_tx_o` | `uart_agent` through `uart_if` | The device on the other end of the console line |
| `i2c_scl_i`, `i2c_scl_o`, `i2c_scl_en_o`, `i2c_sda_i`, `i2c_sda_o`, `i2c_sda_en_o` | `i2c_agent` through `i2c_if` | The device or the host on the bus, with the open-drain lines resolved in `tb.sv` |
| `spi_device_sck_i`, `spi_device_csb_i`, `spi_device_tpm_csb_i`, `spi_device_sd_i`, `spi_device_sd_o`, `spi_device_sd_en_o` | `spi_agent` in host mode through `spi_host_if` | The external SPI host, with its chip select 0 on `spi_device_csb_i`, the flash interface, and 1 on `spi_device_tpm_csb_i`, the TPM interface |
| `spi_host_sck_o`, `spi_host_sck_en_o`, `spi_host_csb_o`, `spi_host_csb_en_o`, `spi_host_sd_o`, `spi_host_sd_en_o`, `spi_host_sd_i` | `spi_agent` in device mode through `spi_device_if` | The external SPI device, with clock and chip select at their idle levels while the chip does not drive them |
| `entropy_src_rng_enable_o`, `entropy_src_rng_valid_i`, `entropy_src_rng_bits_i` | `rng` | The noise source |
| `dram_req_o`, `dram_resp_i` | `sim_dram_wrapper` | The external DRAM |
| `sw_dv_req_o`, `sw_dv_resp_i` | `sim_sram_axi_sink` | The simulation-only sink of the firmware status and log writes |
| `axi_mailbox_req_i`, `axi_mailbox_resp_o` | `axi_mgr_agent` on a Manager-mode `axi_vip_if` | The external manager of the mailbox |
| `mailbox_ext_irq_o` | [A pin driver](#pin-drivers) | The interrupt the external manager receives |
| `rest_of_chip_req_o`, `rest_of_chip_resp_i` | `axi_sub_agent` on a Subordinate-mode `axi_vip_if` | The rest of the chip |
| `ethernet_irq_i` | Tied to 0 in `tb.sv` | The Ethernet controller interrupt, which only the FPGA top drives |
| `dm_jtag_tck`, `dm_jtag_tms`, `dm_jtag_tdi`, `dm_jtag_tdo`, `dm_jtag_trst_n` | The JTAG agents through `jtag_if` | The external debugger |
| `debug_en_i` | [A pin driver](#pin-drivers) | The top-level debug enable |
| `key_o` | [A pin driver](#pin-drivers) | The AES engine outside the chip, which takes the memory encryption key |
| `rollback_counter_i` | [A pin driver](#pin-drivers) | The OTP fuses of the rollback counter |
| `scan_clk_i`, `scan_rst_ni`, `scanmode_i`, `mbist_en_i` | Tied in `tb.sv` to 0, 1, `MuBi4False` and 0 | The DFT controls, held in functional mode, since no testpoint covers scan or memory BIST |
| `*_ram_cfg_i`, `*_ram_cfg_rsp_o`, `rom_cfg_i` | Inputs tied in `tb.sv` to the default configuration, responses left open | The configuration of the memory macros, which the generic RAM and ROM models of simulation ignore |

Clocks and resets in the testbench:

- `sys_clk_if`, a `clk_rst_if`, generates the one clock and the power-on reset on `clk_i` and `rst_ni`.
  `top_chip_dv_base_vseq` applies the reset at the start of every test.
- The AXI taps, the DRAM model, the SW-DV window and the two AXI agents on the chip ports run on `clk_main_infra` from `clkmgr` and on the main reset from `rstmgr`, the clock and reset of the AXI crossbar.
- Each SPI interface takes its reset from the software-controllable reset of the block it faces, so a software reset of that block also resets the agent.
- The JTAG agent drives TCK and TRST_N itself.

Interfaces set into `uvm_config_db`:

- `sys_clk_if`, the clock and reset interface.
- `sw_test_status_vif` and `sw_logger_vif`, the two monitors bound onto the SW-DV window.
- The `axi_if` inside the `axi_vip_if` of each crossbar tap and of each active AXI agent, which the wrapper publishes as `vif` under the agent it names.
- The interface of each agent on the pins, `gpio_vif`, and the `pins_if` of each pin driver.
- `rom_check_vif`, so that a sequence sees the result of the ROM check and the fetch enable of `pwrmgr` without naming DUT hierarchy.
- One `mem_bkdr_util` instance per memory, published under its own name.

`tb/chip_hier_macros.svh` holds the DUT paths of the CPU, the memories and the AXI crossbar.
The memory backdoor instances and the crossbar taps take their paths from there.

### Testbench configurations

- **Software-driven:** a C image runs on CVA6-CHERI and is the primary stimulus source, with UVM sequences supplying everything firmware cannot reach.
  This is the main configuration.
- **AXI driver in place of CVA6:** a build mode in which a UVM AXI manager drives the CVA6 port of the crossbar, so the address map and the memories are reachable without firmware.
  It is described [below](#axi-driver-in-place-of-cva6).

### Common DV utility components

- [`mem_bkdr_util`](../../vendor/lowrisc_ip/dv/sv/mem_bkdr_util/README.md) for backdoor access to the SRAM and the DRAM.
  It takes the hierarchical path as a construction argument, so every path comes from `chip_hier_macros.svh`.
- `rom_ctrl_bkdr_util`, its subclass for the ROM, which carries the scrambling key and nonce so that it reads and writes a word by its logical address.
- `sw_test_status_if` and `sw_logger_if`, described with the [SW-DV window](#sw-dv-window).
- [`clk_rst_if`](../../vendor/lowrisc_ip/dv/sv/common_ifs/README.md) for clock and reset generation.
- `pins_if` for the GPIO pads.
- [`dv_utils_pkg`](../../vendor/lowrisc_ip/dv/sv/dv_utils/README.md) and [`csr_utils_pkg`](../../vendor/lowrisc_ip/dv/sv/csr_utils/README.md) for the shared macros and the register access helpers.

### AXI fabric monitors

`top_chip_dv_env` builds one passive `axi_agent` per host and device port of the AXI crossbar, apart from the SW-DV window port.
Each one sits on a Monitor-mode `axi_vip_if` that `tb.sv` connects to the crossbar port, and publishes every completed transaction to the [AXI fabric scoreboard](#axi-fabric-scoreboard).
Watching both sides of the crossbar lets the scoreboard check routing and payload independently of firmware.

The SW-DV window port has a tap but no agent, so only the [AXI protocol assertions](#assertions) use it.
The DRAM tap sits on the crossbar port, ahead of `axi_riscv_atomics` and the tag controller, so it checks the fabric and leaves the tag controller to its own environment.

### AXI driver in place of CVA6

The `axi_driver_to_cva6_bridge` build mode drives the CVA6 host port of the crossbar from a UVM AXI manager.
A test that needs exact control of the AXI traffic, or that checks the address map and the memories without booting firmware, issues its accesses from a sequence this way.

With `+define+SWAP_CVA6_WITH_AXI_DRIVER`, `tb_cfg` replaces the CVA6 instance with [`axi_driver_to_cva6_bridge`](common/axi_driver_to_cva6_bridge/axi_driver_to_cva6_bridge.sv).
The bridge has the parameters and ports of the `cva6` instance, ignores everything but the clock, the reset and the AXI port, and drives that port from a Manager-mode `axi_vip_if`.
The environment builds an `axi_mgr_agent` on it in this build mode only, and hands its sequencer to the virtual sequencer as `cva6_axi_sqr`.
It also runs the agent's register layer for the whole test and points the default map of the [chip register model](#chip-register-model) at it.

### External mailbox port

The external port of the mailbox is how a system around Mocha exchanges messages with it, so an `axi_mgr_agent` on a Manager-mode `axi_vip_if` plays that system.

- Ports: `axi_mailbox_req_i` and `axi_mailbox_resp_o`, an AXI4 port that the chip converts to AXI4-Lite in front of the mailbox.
  `mailbox_ext_irq_o` is the interrupt of the external side, raised on the conditions its interrupt enables select, and the environment observes it.
  A sequence that waits for a message reads the mailbox status to confirm the cause before it reads the message.
- Clock and reset: those of the AXI crossbar, which the chip uses on this port.
- Checks: the sequence that drives the port checks what the mailbox returns against what firmware sent, since this port is outside the AXI crossbar and the fabric scoreboard does not see it.
  The AXI protocol assertions check the port in both directions.

### Rest-of-chip port

The rest-of-chip port is the AXI manager port through which Mocha reaches the rest of the chip.
An `axi_sub_agent` with its memory model answers it on a Subordinate-mode `axi_vip_if`, so firmware accesses to that range complete and the fabric scoreboard pairs them at the rest-of-chip tap.

- Ports: `rest_of_chip_req_o` and `rest_of_chip_resp_i`.
- Must inject: latency and error responses, through the agent configuration and `axi_sub_rsp_seq`.
  The rest of the chip can stall or reject an access, and firmware and the crossbar have to handle both.

### DRAM model

Mocha has no DRAM controller of its own, and the test images run from DRAM, so `sim_dram_wrapper` stands in for the external DRAM.
It is a PULP `axi_to_mem` in front of a `prim_ram_1p` that answers in one cycle.

- Ports: `dram_req_o` and `dram_resp_i`, behind the tag controller.
- Size: `DRAMPhysicalLength`, the usable DRAM plus the region where the tag controller keeps the tags.
- Backdoor: `mem_bkdr_util[ChipMemDRAM]`, which loads the test image.
  `tb.sv` zeroes the whole model first, since `prim_ram_1p` starts unknown and a read outside the image would carry X into the tag controller.

### SW-DV window

The SW-DV window is how firmware reports to the testbench, and it is a device of the AXI crossbar at `SW_DV_START_ADDR`.
The crossbar routes that range to the `sw_dv_req_o` and `sw_dv_resp_i` port pair, where `tb.sv` connects [`sim_sram_axi_sink`](common/sim_sram_axi/README.md).
The FPGA top connects the same port to its hardware identification logic, so the same image runs on both.

`tb.sv` binds two monitors onto the write port of the window:

- `sw_test_status_if` watches `SW_DV_TEST_STATUS_ADDR`, where firmware writes its progress and its pass or fail verdict, and reports the verdict.
  `top_chip_dv_base_vseq` returns once the verdict is in, then the test drains the scoreboard and ends.
- `sw_logger_if` watches `SW_DV_LOG_ADDR`, where the `DV_LOG_*` macros of `sw/device/lib/test_framework/dv_log.h` write the address of a static log record followed by its arguments.
  The monitor looks the address up in the `<image>.logs.txt` database that the image build extracts from the ELF file, and prints the formatted message in the simulation log.
  Firmware does no string formatting and spends no UART time.

A read of `SW_DV_HW_ID_ADDR` returns `HwIdSimUvm`, which tells firmware that it runs in a UVM simulation.
Both monitors read the lower half of the 64-bit write data, 16 bits for the status and 32 bits for the log, so the locations they watch sit at 8-byte aligned offsets.

### JTAG debug port

The debug module is the PULP `dm_top` behind `dmi_jtag`, and the JTAG port is how an external debugger reaches it.
OpenTitan's [`jtag_riscv_agent`](../../vendor/lowrisc_ip/dv/sv/jtag_riscv_agent/README.md) builds a [`jtag_agent`](../../vendor/lowrisc_ip/dv/sv/jtag_agent/README.md) for the wire protocol, and turns register accesses into system bus accesses of the debug module, which leave on its AXI host port.
[`jtag_dmi_agent`](../../vendor/lowrisc_ip/dv/sv/jtag_dmi_agent/README.md) adds a monitor of the debug module interface (DMI) and a register model of the debug module, with a frontdoor that reaches it over the DMI.

- Role: play the external debugger against the TAP.
- Ports: `dm_jtag_tck`, `dm_jtag_tms`, `dm_jtag_tdi`, `dm_jtag_tdo` and `dm_jtag_trst_n`.
- Must model: the TAP state machine and the DMI transport of the RISC-V debug specification, with the IDCODE and the instruction register length that the Mocha OpenOCD configurations expect, and the DMI address width that `dtmcs` reports.

### Peripheral agents

The UART, I2C and SPI agents play the devices on the other end of each peripheral's pins, so that a smoke test proves the path from the pins to firmware in both directions.

- `uart_agent` receives what firmware transmits and drives the receive line.
  Its monitors stay off until a sequence configures the baud rate and the parity that firmware uses.
  The base virtual sequence uses its transmit monitor for the console trace under `+do_uart_tx_log`.
- `i2c_agent` plays the I2C device or the I2C host, depending on the mode the test puts the block in.
- One `spi_agent` in host mode drives the `spi_device` pins, and one in device mode answers the `spi_host` pins.
- `gpio_pins_if` drives the GPIO inputs and samples the outputs.
  `tb.sv` enables its pull-ups on every pin, so the boot ROM reads GPIO pin 8 high and boots without a bootstrap.

The functional coverage of these agents stays off, since protocol coverage closes at block level.

### Noise source model

`entropy_src` takes its noise from outside the chip, so `rng`, a linear feedback shift register model that the FPGA top uses too, drives `entropy_src_rng_valid_i` and `entropy_src_rng_bits_i` while `entropy_src_rng_enable_o` is high.
It runs on the IO clock and reset, those of `entropy_src`.

### Pin drivers

These ports carry no protocol, so `tb.sv` puts a `pins_if` on each and publishes it to the environment:

- `power_main_ok_i` has a pull-up, so the main domain reports power good from the power-on reset.
- `mailbox_ext_irq_o` is observed, so a sequence on the external mailbox port can wait on it.
- `debug_en_i` comes from an environment configuration knob, which changes only while the chip is held in reset, as the architecture specification requires.
  Its default enables debug.
- `key_o` is observed, so a sequence checks the key that firmware writes.
- `rollback_counter_i` has a pull-up on every bit by default, the value of a counter whose fuses are all blown.
  A sequence can also drive a random value and pass it to firmware, which checks it against the `ROLLBACK_COUNTER` window.

### ROM check observation

`rom_check_if` connects to the report of `rom_ctrl` to `pwrmgr` and to the fetch enable of `pwrmgr`.
A sequence waits on the result of the ROM integrity check through it, without naming DUT hierarchy.

### Chip register model

`cfg.ral` is a register model of the chip as CVA6 addresses it, with one register block per `xbar_peri` device at the base address that `tl_peri_pkg` gives the device.
Mocha has no topgen description to generate it from, so [`top_chip_reg_block`](env/top_chip_reg_block.svh) builds it the way topgen builds an OpenTitan chip model, from the register packages that ralgen generates for each device.
Each block's backdoor is rooted at the device's instance in `top_chip_system`, so a test can read which instance a frontdoor access reached.

In the [AXI driver configuration](#axi-driver-in-place-of-cva6) the frontdoor accesses of the model go through the register layer of the AXI manager agent, so `csr_rd`, `csr_wr` and the other `csr_utils_pkg` tasks reach the devices along the path a CVA6 load or store takes.
In the software-driven configuration firmware owns the bus, so only backdoor accesses through the model work.
`top_chip_dv_base_vseq` resets the mirror of the model along with the power-on reset.

## Stimulus strategy

A C test image on CVA6-CHERI is the primary stimulus source.
It drives the design with register writes, memory accesses, traps and interrupts, as production software does.
`mocha_add_test` in `sw/cmake/tests.cmake` builds every test image twice, a vanilla image and a CHERI image, and `top_chip_sim_cfg.hjson` carries one test per image that applies, the CHERI one suffixed `_cheri`.

UVM sequences drive what firmware cannot reach: the pins of the peripherals, the external mailbox port, the rest-of-chip port, the JTAG port and the power-on reset.

Firmware and sequences coordinate through the [SW-DV window](#sw-dv-window).
In a typical exchange, firmware logs that it has reached a point, the sequence reacts on the pins, and firmware checks the effect and writes its verdict.
A sequence waits on a status value of `sw_test_status_if` or on a message printed by `sw_logger_if` to know when to act.
A sequence also writes values into the image before firmware reads them, through `sw_symbol_backdoor_overwrite`, which finds a constant in the ELF file and overwrites it in memory.
That is how a randomised payload, length or identifier reaches firmware.

Tests in the AXI driver configuration run no firmware, and the virtual sequence is the whole test.

### Test list strategy

The [testplan](../data/chip_testplan.hjson) holds the list of tests, built on these principles:

- A smoke test verifies one block, with the register reachability and the one integration-unique path that the [smoke test expectations](../../../doc/proj/stages.md#smoke-test-expectations) ask for.
  The ports of the block under test are connected to its agent, never tied off.
- Checks that belong to no single block get a test of their own.
  The consolidated interrupt routing test raises each interrupt-capable source and checks its machine-mode delivery to CVA6: through `INTR_TEST` where the block has one, and through the block's own event where it has none.
  A smoke test per crossbar checks its address decoding, and the test framework tests prove the SW-DV signalling every other verdict depends on.
- The steps of a test are directed, and the values are randomised: payloads, byte counts, identifiers and offsets that the sequence picks, patches into the image or drives from an agent.
  Smoke tests stay short and deterministic in their steps.
- Every testpoint runs both firmware images, unless the testplan names one variant only.

Stage split:

- A V1 testpoint covers the nominal path of a block or an integration path.
- V2 adds what the [V2 checklist](../../../doc/proj/stages.md#top-level-v2-sign-off-checklist) asks for and Mocha has: every chip interface exercised end to end, interrupts from real events and in supervisor mode, the cross-block paths such as `rom_ctrl` using KMAC at boot, and the software reset and the reset requested by the debug module.

### Test sequences

Test sequences live in `env/seq_lib`.
`top_chip_dv_base_vseq` applies the power-on reset before its body and waits for the software verdict after it.
It also holds what the other sequences share: backdoor access to software symbols and to the memories, and the console UART trace.
The other virtual sequences extend it, and a test whose firmware needs no external stimulus runs `top_chip_dv_base_vseq` itself.
A sequence in the AXI driver configuration clears `do_wait_for_sw_test_done`, since no software runs and the test ends when the sequence does.

`top_chip_dv_base_test` creates the virtual sequence that `+UVM_TEST_SEQ` names, randomises it and starts it on the virtual sequencer.
DVSim passes `+UVM_TEST_SEQ` from the `uvm_test_seq` of each test in `top_chip_sim_cfg.hjson`.

## Coverage

This environment owns integration coverage, the paths no block sees, and leaves what each block collects to its own environment.

The [vPlan](#verification-plan) is the authority for what coverage is expected, and the [testplan](#testplan) holds the testpoints required to reach it.
The stages page defines the closure targets of each stage.

Functional coverage:

- `top_chip_dv_env_cov` holds the top-level functional coverage model, defined from the coverage items of the vPlan, and the environment hands it to the virtual sequencer.
- The integration paths it covers are those of [what top-level tests cover](../../../doc/proj/stages.md#what-top-level-tests-cover): each interrupt source delivered to CVA6, through the PLIC or as the machine timer interrupt, each manager to each subordinate the scoreboard pairs, in both directions with the response it got and the CHERI tag it carried, each boot path, and each chip port exercised by its agent.
- The AXI fabric scoreboard samples the crossbar coverage on each pair once its comparison has passed, so the coverage counts only checked transactions.
- The agents on the pins collect no coverage of their own, since protocol coverage closes at block level.

Code coverage:

- Line, branch, toggle and FSM coverage are collected on the top-level glue logic, with the IPs verified at block level black-boxed, as `TOP_GLUE_CODE_COVERAGE_90` and `TOP_GLUE_CODE_COVERAGE_100` define.
  The coverage configuration of `top_chip_sim_cfg.hjson` sets that scope.
- DVSim's unreachability analysis excludes the code that formal analysis proves unreachable.
- A manual exclusion needs a written justification and a review, as `TOP_GLUE_CODE_COVERAGE_100` asks.

DVSim collects coverage in its `cov` mode, which the `nightly` regression enables, and merges the databases of a regression with the tools of the simulator.
DVPlan annotates each vPlan item with its merged result, so the holes show item by item.

## Self-checking strategy

Checking is split between these mechanisms, each with its own claims:

1. Firmware checks first.
   The C test computes the expected result, compares it with what it reads back, and writes its verdict to the test status location of the SW-DV window, where `sw_test_status_if` reports it.
   The test framework testpoints check both verdicts.
   In the negative one, firmware writes the fail token and the testbench has to report the failure before the timeout.
   `TOP_BOOT_INFRA_PASSING` requires both before any other firmware verdict counts.
2. The sequence that drove a chip port checks what came back on it, against what it drove or what firmware was told to send.
   A JEDEC ID read over SPI, a pattern on the GPIO pads and a message on the external mailbox port are checked there.
3. The [AXI fabric scoreboard](#axi-fabric-scoreboard) checks every transaction between the crossbar ports it watches, in every test, whatever firmware checks.
4. [Assertions](#assertions) check the AXI protocol on every AXI interface of the testbench, and the assertions of the integrated blocks run inside the DUT.

Wherever firmware cannot see the effect, at the pins, on the external AXI ports and in the fabric between the managers and the devices, the testbench observes it independently.
`sys_timeout_cycles` and `+test_timeout_ns` are testbench watchdogs against hangs, and set no latency requirement on the design.

### AXI fabric scoreboard

`top_chip_dv_axi_scoreboard` receives every completed transaction from the [AXI fabric monitors](#axi-fabric-monitors).
It pairs each manager completion with the transaction that reached the subordinate its address maps to, by direction and by the device-side ID, which carries the index of the manager.
The direction is part of the key because AXI orders nothing between the read and the write channels, and Mocha reuses IDs across them.

For each matched pair it checks:

- Routing: the transaction reached the port the address map sends it to.
  A transaction that arrives at another port is reported as `SCB_MISROUTE`.
- Attributes: address, length, size, burst, lock, cache, protection, quality of service, region and user.
  The crossbar passes these through unchanged, so any difference is a fault.
- Payload: write data and strobes, read data, both responses, and the user fields beat by beat.
  WUSER and RUSER carry the CHERI capability tag, so these are what catch tag corruption.

It leaves two kinds of access out of the pairing:

- The SW-DV window, a simulation-only sink that no agent watches, so nothing arrives to match a manager access.
- Unmapped accesses, which the crossbar answers from its own error subordinate, so they never reach a tap.
  CVA6 fetching speculatively past a mapped region does this legitimately.
  The scoreboard checks that every response the manager got was a DECERR, and that no subordinate tap holds an unmatched transaction with the same ID and direction.

The scoreboard holds its own copy of the address map, taken from the memory map of the [architecture specification](../../../doc/ref/arch.md#memory-map), so a wrong base address or size in the RTL shows up as a misroute.
It checks at build time that it holds one range per crossbar device.
An AXI fabric reset flushes it.

The monitors publish completed transactions, and the manager and subordinate sides of one transaction complete at different times.
Before the run phase ends, the environment waits for the scoreboard to drain, every completion matched on both sides and held so for a few cycles.
CVA6 keeps fetching after firmware has reported its verdict, so the wait is for the queues to empty, and the scoreboard stops recording once they have.
A transaction that never completes on either side leaves nothing in the queues, and the test timeout catches the hang it causes.
The end of the run reports these errors:

- `AXI_DRAIN_TIMEOUT`: a completion on one side was still unmatched when the wait gave up.
- `SCB_NO_COMPARISONS`: the run compared nothing at all, which usually means a tap is not connected.
  A test in which every manager access should stall clears `cfg.exp_axi_traffic`, and the scoreboard then reports any comparison instead.
- `SCB_DRAIN_DROP`: a manager completion that no subordinate completion matches.
- `SCB_DRAIN_ERROR`: a subordinate completion that no manager completion matches.

The scoreboard does not model the devices behind the crossbar, and holds no memory model.
It checks that the fabric carries each transaction unchanged to the right place, and firmware or the driving sequence checks what the device did with it.

### Assertions

Assertions running in every test:

- The AXI protocol, from the manager and the subordinate assertions of the [AXI agent](../../ip/dv/axi_agent/README.md#protocol-assertions).
  `tb_cfg` elaborates the two bind modules that add them to every `axi_if`, so they check each tap of the crossbar, the SW-DV window included, and the interface of each active AXI agent.
  On a host port they check the host as manager and the crossbar as subordinate, and on a device port the crossbar as manager and the device as subordinate.
  A test that breaks the protocol of one side on purpose turns the checks of that side off through the `axi_if` settings.
- The writes into the SW-DV window, which use only the low 32 address bits and the low four strobes, since the monitors bound onto it sample only those (`AddrUpperBitsZero_A`, `DataUpperBitsZero_A` in `tb.sv`).
- The assertions inside the integrated blocks, which stay enabled in every UVM simulation.

## Test image and backdoor initialisation

The environment backdoor-loads the firmware at the start of the run phase, before the virtual sequence releases the power-on reset:

- ROM: the boot ROM, `bootrom_scrambled.vmem`, which the software build scrambles with `scramble_image.py`, from `hw/data/top.hjson` and `hw/data/secrets.testing.hjson`, with the expected digest in its top words.
  It is loaded through `rom_ctrl_bkdr_util`, which takes the same scrambling key and nonce from `top_pkg`.
  After the reset, `rom_ctrl` digests the ROM apart from its top words, which hold the expected digest, and compares the two.
- DRAM: the test image, linked by `mocha_dram.ld` at the base of the DRAM, where the boot ROM jumps.
- SRAM: zeroed by `tb.sv`, so that no X leaves it through its AXI port.
  No backdoor initialises the SRAM tags.

Each memory takes its image from a plusarg, `+<memory>_image_file`, where `<memory>` is an entry of `chip_mem_e`.
DVSim builds the images listed in the `sw_images` of a test with CMake, through `util/build_sw_collateral_for_sim.py`, and the `run_opts` of the test give the plusargs.
For an image that logs, the build also extracts the log database that `sw_logger_if` reads.
The software tree owns the images, and DV owns how they are loaded and which image each test takes.

## Formal verification

Formal property verification runs through DVSim with the standard formal flow.
[`top_chip_fpv_ip_cfgs.hjson`](../formal/top_chip_fpv_ip_cfgs.hjson) groups the formal targets of the blocks integrated in the top: the PLIC, and the debug module, where the proof covers the assertions on its debug-disable tie-off.
The vPlan records which items formal closes.

```console
dvsim hw/top_chip/formal/top_chip_fpv_ip_cfgs.hjson --select-cfgs rv_plic_fpv
```

## Other verification methods

### Software tests on Verilator

The Verilator testbench under `verilator/` instantiates `top_chip_system` with DPI models on its pins and no UVM.
`mocha_add_test` registers each software test on it, in both images, as a `ctest` target unless the test opts out with `SKIP_VERILATOR`, so the same images run without the commercial simulator.
CI runs the tests not labelled slow on every pull request, and the nightly workflow runs the slow ones with tracing.
A debug test also drives the debug module from OpenOCD through a JTAG DPI model.

```console
ctest --test-dir build/sw -R sim_verilator -LE slow
```

The [developer guide](../../../doc/ref/dev_guide.md#simulation) gives the build steps.

### FPGA

`chip_mocha_genesys2` puts `top_chip_system` on the Genesys 2 board, and `mocha_add_test` registers each software test on it too, in both images, unless the test opts out with `SKIP_FPGA`.
CI runs them on a board, with a debug test through OpenOCD, so the images are exercised on hardware at speed.

### X-propagation

At V3, `TOP_XPROP_CLEAN` asks for simulation with X-propagation enabled, through the DVSim `xprop` mode, and for no X source in driven logic, which a passing firmware verdict alone does not show.

## Tools

[`tool_data.json`](../../../tool_data.json) at the repository root pins the versions of the EDA tools, and `uv.lock` pins DVSim.

| Tool | Role in top-level verification |
| :---- | :---- |
| Xcelium | Primary simulator, running the full UVM environment |
| vManager | Coverage merge and analysis, through `imc` |
| Jasper | Formal property verification |
| Verilator | The Verilator testbench that runs the software tests |
| Vivado | Bitstreams for the Genesys 2 FPGA |
| FuseSoC | File lists for DVSim and the Verilator build |
| DVSim | Build and run of the simulation and formal flows, and the regression reports |
| DVPlan | vPlan authoring, and back-annotation of results into it |

## Building and running tests

Simulations are built and run with DVSim.
The simulation configuration of the top is `top_chip_sim_cfg.hjson`, named `top_mocha_sim`, and its default tool is Xcelium.

DVSim and the simulators come with the development shell, which finds the commercial tools through the lowRISC EDA configuration that `LOWRISC_EDA_CONFIG` names.
Run the commands below inside `nix develop`, or prefix each one with `nix run .#baremetal --`.

Run one test:

```console
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke
```

`-i` names a test of the simulation configuration, which maps to a C program and a virtual sequence.
A test in the AXI driver configuration selects its build mode in `top_chip_sim_cfg.hjson`, so it runs the same way.

Run the smoke regression:

```console
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i smoke
```

`mocha_sim_cfgs.hjson` aggregates the simulation configurations of the integrated blocks and of the top level.
Select the top level, or one block, from it:

```console
dvsim hw/top_chip/dv/mocha_sim_cfgs.hjson --select-cfgs top_mocha_sim -i smoke
dvsim hw/top_chip/dv/mocha_sim_cfgs.hjson --select-cfgs uart -i smoke
```

Common DVSim options:

```console
# Run with a fixed seed
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke -fs 123456789
# Open the simulator GUI for interactive debug
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke -gd
# Raise the UVM verbosity to UVM_DEBUG
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke -v d
```

`dvsim --help` lists the others.

Plusargs go in the `run_opts` of a test in `top_chip_sim_cfg.hjson`, or on the command line through `--run-opts`:

- `+max_quit_count=N` stops the simulation after `N` errors, through `uvm_report_server::set_max_quit_count()`.
- `+test_timeout_ns=N` sets the UVM timeout of the test, through `uvm_root::set_timeout()`.
- `+do_uart_tx_log=1` logs each line firmware prints on the console UART under the `UART_TRACE` ID, from the point firmware reports that it is in the test.
  Tests whose firmware reports a mismatch with `uprintf` set it in their `run_opts`.
  It takes effect in any virtual sequence whose body calls the body of `top_chip_dv_base_vseq`.
  The simulation stops when firmware reports a failure, so the last characters firmware queued in the UART may not appear.

```console
dvsim hw/top_chip/dv/top_chip_sim_cfg.hjson -i uart_smoke --run-opts "+max_quit_count=10"
```

## Regressions

The simulation configuration defines these regressions:

- `smoke`: the V1 smoke regression of the stages page, the per-block smoke tests and the cross-cutting checks, in both firmware images where they apply.
- Per-block regressions, each named after its block, with the top-level tests of that block.
  `top_chip_sim_cfg.hjson` lists them, and after a change you run the one of the block you changed.
- `all`: the full test suite, with each test run as many times as its `reseed` asks.
- `all_once`: the full test suite, each test run once.
- `nightly`: the same runs as `all`, with coverage collected.
- `V1`, `V2`, `V3`: one regression per stage of the [testplan](../data/chip_testplan.hjson) that has testpoints, running the tests they map.

The COSMIC nightly regression publishes its results on the dashboard linked from the [repository README](../../../README.md#verification).
`TOP_SMOKE_REGRESSION_IN_CI` and `TOP_WEEKLY_REGRESSION` rely on that run.

## File tree

The tree below lists the main files of the testbench and what each one holds.
The FuseSoC cores give the complete source lists.

```
dv/
  top_chip_sim_cfg.hjson         Simulation configuration of the top: tests, build modes and regressions.
  mocha_sim_cfgs.hjson           Batch configuration listing the top and the integrated blocks.
  cmake.hjson                    Software build command DVSim runs for each test.
  top_chip_sim.core              FuseSoC core of the sim target.
  common/
    axi_driver_to_cva6_bridge/   AXI manager on the CVA6 ports, for the AXI driver configuration.
    sim_dram_axi/                DRAM model on the DRAM port.
    sim_sram_axi/                SW-DV window on the SW-DV port, and its README.
  doc/
    tb.svg                       Block diagram of the testbench.
  env/
    top_chip_dv_env_pkg.sv       Package: memory enumeration, clocks, SW-DV window addresses.
    top_chip_dv_env_cfg.sv       Environment configuration: images, agent configurations, register model, knobs.
    top_chip_dv_env.sv           Environment: builds the agents and the scoreboard, loads the images.
    top_chip_dv_env_cov.sv       Functional coverage model.
    top_chip_dv_virtual_sequencer.sv  Virtual sequencer: agent sequencers and monitor FIFOs.
    top_chip_dv_axi_scoreboard.sv     AXI fabric scoreboard.
    top_chip_reg_block.svh       Chip register model, one block per xbar_peri device.
    top_chip_ral_pkg.sv          Package of the chip register model.
    top_chip_ral.core            FuseSoC core generating the register packages of the devices.
    rom_check_if.sv              Observation of the ROM check result and the pwrmgr fetch enable.
    mem_clear_util.sv            Memory clearing that does not rely on the byte layout mem_bkdr_util assumes.
    seq_lib/
      top_chip_dv_base_vseq.sv   Reset, software verdict, backdoor and UART trace helpers.
      top_chip_dv_vseq_list.sv   Include list of the virtual sequences.
  test/
    top_chip_dv_base_test.sv     Base test: memory loading, sequence selection, watchdogs and drain.
    top_chip_dv_test_pkg.sv      Test package.
  tb/
    tb.sv                        Testbench top: clock, DUT, models, interfaces, backdoors, run_test.
    tb_cfg.sv                    Elaboration configuration: assertion binds and the CVA6 swap.
    chip_hier_macros.svh         Hierarchical paths into the DUT.
  verilator/                     Verilator testbench for the software tests, separate from the UVM testbench.
```

## Testplan

The [testplan](../data/chip_testplan.hjson) holds the simulation testpoints, the stage of each, and the tests that map them.
A testpoint lists the vanilla and the CHERI test when it runs in both images.

## Verification plan

The vPlan, `data/top_mocha_vplan.hjson`, is written for DVPlan.
Each item states what has to be covered, from the specifications, the stage it belongs to, and the evidence that closes it.
That evidence is functional coverage, code coverage, an assertion, a formal proof, a test result, or a manual record where nothing can be measured.
