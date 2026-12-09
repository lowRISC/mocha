// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Mocha System parameters and Peripheral layout.

#pragma once

#include "hal/clkmgr.h"
#include "hal/dv.h"
#include "hal/entropy_src.h"
#include "hal/ethernet.h"
#include "hal/gpio.h"
#include "hal/i2c.h"
#include "hal/mailbox.h"
#include "hal/plic.h"
#include "hal/pwrmgr.h"
#include "hal/rom_ctrl.h"
#include "hal/rstmgr.h"
#include "hal/spi_device.h"
#include "hal/spi_host.h"
#include "hal/timer.h"
#include "hal/top_port_interface.h"
#include "hal/uart.h"

/* System clock period in nanoseconds (20 ns) */
#define SYSCLK_NS (20)

enum : uint64_t {
    /* System clock frequency (50 MHz) */
    system_clock_frequency = 50000000ul,
    /* System clock cycles per microsecond */
    cycles_per_us = (system_clock_frequency / 1000000u),
};

static const uintptr_t sram_base = 0x10000000ul;
static const uint64_t sram_length = 0x00020000ul;
/* Window of the AXI port that leads out to the rest of the chip, the Ethernet MAC on the FPGA */
static const uintptr_t rest_of_chip_base = 0x30000000ul;
static const uint64_t rest_of_chip_length = 0x00008000ul;
static const uintptr_t dram_base = 0x80000000ul;

/* In order of memory map */
rom_t mocha_system_rom(void);
void *mocha_system_sram(void);
void *mocha_system_debug_module(void);
mailbox_t mocha_system_mailbox(void);
top_port_interface_t mocha_system_top_port_interface(void);
ethernet_t mocha_system_ethernet(void);
void *mocha_system_rest_of_chip(void);
gpio_t mocha_system_gpio(void);
clkmgr_t mocha_system_clkmgr(void);
rstmgr_t mocha_system_rstmgr(void);
pwrmgr_t mocha_system_pwrmgr(void);
rom_ctrl_t mocha_system_rom_ctrl(void);
entropy_src_t mocha_system_entropy_src(void);
uart_t mocha_system_uart(void);
i2c_t mocha_system_i2c(void);
spi_device_t mocha_system_spi_device(void);
timer_t mocha_system_timer(void);
spi_host_t mocha_system_spi_host(void);
plic_t mocha_system_plic(void);
void *mocha_system_dram(void);
dv_window_t mocha_system_dv_window(void);
