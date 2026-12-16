# Architecture

The Mocha architecture contains two crossbars.<!-- ibyb3i_x -->
One crossbar is 64-bit width and is meant for the main memory.<!-- iiu1i5_x -->
The other crossbar is uncached and meant to contain the peripherals.<!-- e16ysv_x -->
Because most of these peripherals are imported from OpenTitan, in the first instance this bus is implemented as a TileLink Ultra-Lightweight bus with 32-bit width.<!-- ch8b58_x -->

![Mocha block diagram](../img/mocha.svg)<!-- m00a78_x -->

## Clock domains

There are three clock domains in Mocha.<!-- rfj4pd_x -->

1. Main: The main clock domain is the high-speed clock domain that runs the CVA6 core as well as the AXI crossbar it connects to, the AXI tag controller, debug module and the SRAM.<!-- yj8kx5_x -->
2. IO: The IO clock drives most of the peripherals and runs at a lower speed than the main clock.<!-- xe90jz_x -->
   It drives the TileLink bus and most of the peripherals that are connected to it like the UART and the SPI device.<!-- 4vkzbx_x -->
3. AON: The always on clock is also a low-speed clock with the difference being that it is always on.<!-- s61dxh_x -->
   Both the main and IO clocks can be disabled and are turned off when a system reset is requested.<!-- 68url6_x -->
   The always on clock drives the clock, reset and power managers and allows the system to come out of reset.<!-- w5ylk6_x -->

## Reset domains

The resets are derived from the power-on reset on the top-level `rst_ni` input.<!-- 3yv1wh_x -->
The JTAG TAP reset is the exception: `dm_jtag_trst_n` comes straight from a pin to the debug module and does not pass through the reset manager.<!-- yza50i_x -->
There are five resets in our architecture:<!-- 9g9uej_x -->
1. The AON reset resets the logic on the always-on clock.<!-- qpdwd4_x -->
2. The main reset resets everything on the main clock.<!-- 44pvix_x -->
3. The IO reset resets everything on the IO clock, except for the ones that have a separate software reset.<!-- rve9kz_x -->
4. Individual software-controllable resets for SPI device, SPI host and I2C to recover from protocol errors.<!-- ih9zw0_x -->
5. The debug reset resets the debug module separately.<!-- 6waem2_x -->

The debug reset is kept separate from the main reset so that the debug module can reset the main domain while excluding itself from that flow.<!-- iq6ugn_x -->
Such a request always asserts the main reset, but only asserts the debug reset when debugging is disabled at the top level.<!-- f5qo8i_x -->

In Mocha the debug module is the only source of hardware reset requests.<!-- 6upgjf_x -->
Software can also reset the whole system by writing the reset manager's `RESET_REQ` register.<!-- h51zvb_x -->
Unlike a request from the debug module, the software reset also resets the debug module.<!-- adhb0f_x -->

The vendored [theory of operation](../../hw/top_chip/ip_autogen/rstmgr/doc/theory_of_operation.md) describes the reset trees and their behaviour correctly, but it is written for the OpenTitan configuration and differs from Mocha, mainly:<!-- skwcio_x -->

1. It says the power-on reset is driven by AST; Mocha has no AST block, so the power-on reset is driven by `rst_ni`, an input to the Mocha enclave.<!-- lnxfen_x -->
2. It lists the OpenTitan set of software resettable blocks, which includes `usbdev`. Mocha has no USB device.<!-- rqguia_x -->
3. It names `sysrst_ctrl` and `aon_timer` as peripherals capable of requesting a reset. Neither exists in Mocha.<!-- 9x0qbx_x -->
4. It says `ALERT_INFO` and `CPU_INFO` record the alert status and CPU state before a reset. Mocha ties the alert and CPU dump inputs off, so neither register ever captures anything meaningful.<!-- iyamrn_x -->

## Power domains

Mocha has two power domains, `Aon` and `Main`.<!-- ng5cds_x -->
The always on domain is always powered and clocked and holds the clock, reset and power managers.<!-- 57toat_x -->
The rest of Mocha sits in the main domain, which can be clock or power gated to enter a low power state while the always on domain waits for a wakeup.<!-- boexf1_x -->
Nothing in Mocha needs to be powered independently of those two, so there are no further domains, and the reset tree and the clock enables are organised per domain.<!-- 84r0bb_x -->

The always on domain listens to:<!-- bdqdkb_x -->

1. A power good indication for the main domain and a validity indication for each source clock.<!-- lvtp3p_x -->
   The main domain has to be held in reset until its supply and its clocks are stable, and a later loss of main power has to take the chip through a full reset rather than let it carry on.<!-- qwm70c_x -->
2. An external reset request, so that a surrounding SoC can reset the enclave, and an external wakeup request, so that it can bring the main domain back from low power.<!-- e2k9ck_x -->
3. A reset request from the debug module, which has to reset the main domain without resetting the debug module itself, as described under [reset domains](#reset-domains).<!-- cdyqu3_x -->
4. An indication that the core is idle, as low power may only be entered once software has asked for it and the core has stopped executing.<!-- tefcy6_x -->
5. The result of the ROM integrity check, which has to pass before the core is released and the ROM is made reachable.<!-- 1fywj5_x -->
6. DFT enable and debug enable, which still need to be hooked up to the top.<!-- lz4jh2_x -->

Mocha ties the power and clock indications, the external requests and the idle indication off, so it boots straight into its running state and takes a hardware reset request only from the debug module.<!-- nmyhcg_x -->
CVA6-CHERI reports nothing when it stops executing either, so low power cannot be entered at all and the main domain is always powered.<!-- 6qzz27_x -->

## Memory map

This is the current memory map for Mocha, where the base and top addresses are inclusive, and reserved is the amount of memory reserved for this function:<!-- mcbp27_x -->

<!-- BEGIN generated memory map -->
| Base address | Top address | Reserved   | Function           |
|--------------|-------------|------------|--------------------|
| 0x00080000   | 0x00087fff  | 32.0 kiB   | ROM                |<!-- tm13gh_x -->
| 0x10000000   | 0x1001ffff  | 128.0 kiB  | SRAM               |<!-- lhfz6r -->
| 0x20000000   | 0x2000ffff  | 64.0 kiB   | DEBUG_MODULE       |<!-- sgfpp0_x -->
| 0x20010000   | 0x2001ffff  | 64.0 kiB   | MAILBOX            |<!-- z1bwrt_x -->
| 0x20020000   | 0x2002ffff  | 64.0 kiB   | DV_SW_IFC          |<!-- u122px_x -->
| 0x20030000   | 0x2003ffff  | 64.0 kiB   | TOP_PORT_INTERFACE |
| 0x30000000   | 0x3000ffff  | 64.0 kiB   | ETHERNET           |<!-- 2z3zns_x -->
| 0x40000000   | 0x4000ffff  | 64.0 kiB   | GPIO               |<!-- l5wm3d_x -->
| 0x40020000   | 0x4002ffff  | 64.0 kiB   | CLKMGR             |<!-- zuyj1v_x -->
| 0x40030000   | 0x4003ffff  | 64.0 kiB   | RSTMGR             |<!-- n2dywn_x -->
| 0x40040000   | 0x4004ffff  | 64.0 kiB   | POWER_MANAGER      |<!-- vtnnyw_x -->
| 0x40050000   | 0x4005ffff  | 64.0 kiB   | ROM_CTRL           |<!-- ov4jpa_x -->
| 0x40060000   | 0x4006ffff  | 64.0 kiB   | ENTROPY_SRC        |<!-- s8gkf4_x -->
| 0x41000000   | 0x4100ffff  | 64.0 kiB   | UART               |<!-- heoi9y_x -->
| 0x42000000   | 0x4200ffff  | 64.0 kiB   | I2C                |<!-- 94u3qu_x -->
| 0x43000000   | 0x4300ffff  | 64.0 kiB   | SPI_DEVICE         |<!-- vniczf_x -->
| 0x44000000   | 0x4400ffff  | 64.0 kiB   | TIMER              |<!-- gjk3vu_x -->
| 0x45000000   | 0x4500ffff  | 64.0 kiB   | SPI_HOST           |<!-- jkyz51_x -->
| 0x48000000   | 0x4fffffff  | 128.0 MiB  | PLIC               |<!-- pfftm1_x -->
| 0x80000000   | 0xbf7fffff  | 1016.0 MiB | DRAM               |<!-- 04smz7_x -->
<!-- END generated memory map -->

The main crossbar decodes only the first 4 kiB of DEBUG_MODULE, the first 256 bytes of DV_SW_IFC, the first 48 bytes of TOP_PORT_INTERFACE and the first 32 kiB of ETHERNET.<!-- l54ys8_x -->
It answers an access to the rest of these ranges with a decode error (DECERR).<!-- 3hvmn2_x -->

## Top-level interface

The Mocha top will need a few top-level inputs.<!-- i7mqt7_x -->
Some of these are listed here:<!-- 1cwb13_x -->
- Clock outputs from PLLs.<!-- p4bt5a_x -->
- Main domain power good indication.
- Rollback counter backed by OTP.<!-- 7215fb_x -->
- Debug enable pin which should only be changed when holding Mocha in reset. <!-- 5fh61t_x -->
- Design for test pin.
- True random noise source to drive the entropy source.<!-- 8u3w8m_x -->
- AXI subordinate port to connect to the mailbox.<!-- fna4to_x -->

In terms of output, the top-level will need output signals:<!-- tvdygx_x -->
- Key to provide an AES engine outside of the secure enclave with the memory encryption key.<!-- fv7l7k_x -->
- AXI manager port to interact with the rest of the chip.<!-- du1glx_x -->

## CVA6-CHERI

Mocha will instantiate CVA6-CHERI.<!-- t7q0t4_x -->
This is specified in [cva6-cheri.md][cva6-cheri-spec].<!-- v78vdz_x -->

## SRAM specification

The static random-access memory (SRAM) in CHERI Mocha is mainly used as the stack and heap for the boot firmware that lives in the read-only memory (ROM).<!-- 21k32t_x -->
However, it should also be possible to execute from SRAM.<!-- lhjkel -->
Once code starts executing from dynamic random-access memory (DRAM), we don't envision using SRAM anymore.<!-- a3l94p_x -->

The SRAM block has four ports:<!-- qohtih -->
- Clock input<!-- 947rwh -->
- Reset input<!-- rrni5j -->
- AXI4 request input from the main SoC sub-system crossbar<!-- pgo845 -->
- AXI4 response output back to the main crossbar<!-- n5txiq -->

Inside the block it translates the AXI4 requests into an SRAM interface that our primitive RAM wrappers use.<!-- vknoin -->
It needs to support AXI4 protocol including:<!-- mcykq8 -->
- Bursts, where the last signal must be indicated correctly.<!-- o02amt -->
- Response must have the same AXI4 ID as the request<!-- 4t4cew -->
- Atomic support is *excluded*. An atomic accesses should return an error.<!-- bsi4rc -->
- The data width is 64 bits.<!-- jeluga -->
- The address range and size of the SRAM are defined in the [memory map](#memory-map). For accesses outside this range, the xbar must return a decode error (DECERR), including if only part of the burst is outside the memory range.<!-- u0s8nt -->
- Responses must return within a bounded amount of time that may be proportional to the length of the burst.<!-- 34ld5i -->
- Only aligned 64-bit accesses are allowed.<!-- lfcb7q -->

There needs to be 1 CHERI tag bit per 128-bit aligned region.<!-- 01skcc -->
A tag should only be set to 1 by writing a full 128-bit aligned region.<!-- 8rlwol -->
This 128-bit aligned transaction must be part of a single burst.<!-- 35vdeg -->
The CHERI tag bits are communicated through a single user bit per AXI4 flit (`wuser` and `ruser` for writes and reads respectively).<!-- u95b14 -->
There should be an assertion to notify when writes occur where `wuser` is set to 1 which is not part of a full capability write.<!-- bj8we7 -->
There should also be an assertion for `wuser` mismatches, where one part of the capability is marked as valid while another is invalid in the same transaction.<!-- 9a3xf6 -->
If a portion of the 128-bit aligned region is written it must clear the tag for the whole region including when a partial write strobe is used.<!-- 893tz4 -->

Reads that only read part of a 64-bit value are allowed from valid capability regions, but these reads should have their tag cleared in the response.<!-- raa5pw -->
These reads do not modify the state of the tag in memory.<!-- 832lpx -->
Burst reads from the SRAM must have the appropriate CHERI tags set for each address, so a valid capability must have the user bits set for both of the 64-bit flits it is being sent back, and a mixture of capability and non-capability data is allowed in a burst.<!-- kn6exz -->
The SRAM is allowed to mark a capability as invalid by setting one or both of the `ruser` bits to zero, so the core must AND the two `ruser` values together to determine the validity of a capability.<!-- af8sx6 -->
Tags should be stored in a separate block of memory from the data, this is to allow future optimisations where bulk-reads of tags are desired.<!-- lzoy40 -->

The initial value of the data in the SRAM is undefined, while the tags must be zero at start-up to avoid reading valid capabilities from uninitialised memory.<!-- hqbiau -->

## AXI to TL-UL converter specification

The AXI to TL-UL converter (`axi_to_tlul`) connects a 64-bit AXI4 subordinate port to a 32-bit TL-UL host port.
Mocha has two of them: one from the main crossbar to the TL-UL crossbar of the peripherals, and one in front of the ROM.

The converter takes the beats of an AXI4 transaction in order.
It turns each beat into one TL-UL access per 32-bit word that holds bytes of the beat, in address order.
A 64-bit beat with bytes in both of its words therefore becomes two accesses, and any other beat becomes one.
Every access has `a_size` 2 and the address of its word:
- A read beat reads its words with `Get`, with every bit of `a_mask` set.
- A write beat writes the bytes whose `WSTRB` bit is set, with `a_mask` equal to the strobes of the word: `PutFullData` when all four are set, `PutPartialData` otherwise.
  A word with no strobe set may get a `PutPartialData` with an empty mask, or no access.
  Strobes that are not contiguous within a word give an `a_mask` that is not contiguous either, which some TL-UL devices answer with `d_error`.

The converter never accesses a word that holds no byte of the transaction.
It returns the read data of a beat, and the write response of a transaction, only once their TL-UL accesses have completed.
It needs its TL-UL responses in the order of its requests, which the TL-UL crossbar and the ROM of Mocha keep.
A TL-UL error response (`d_error`) must give SLVERR on that read beat, or on the write response of the transaction, which [#829] tracks.
Every access carries `instr_type_i` in `a_user.instr_type`, and the TL-UL command and data integrity in `a_user`.
The ROM converter sets `instr_type_i` to `MuBi4True` and the peripheral one to `MuBi4False`.

The converter supports INCR bursts of any length and FIXED bursts of one beat.
It answers WRAP bursts, and FIXED bursts of more than one beat, with SLVERR and no TL-UL access.
It does not support exclusive accesses: it ignores `AxLOCK` and answers as for a normal access, never with EXOKAY, as AMBA AXI H.c A7.2.3 requires.
Atomic transactions are not supported and must get SLVERR with no TL-UL access, which [#935] tracks.
The address bits above bit 31 must be zero, since TL-UL addresses are 32 bits wide.

[cva6-cheri-spec]: ./cva6-cheri.md
[#829]: https://github.com/lowRISC/mocha/issues/829
[#935]: https://github.com/lowRISC/mocha/issues/935
