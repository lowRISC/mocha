// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Walk every PLIC source that an on-chip IP drives and check that its interrupt reaches the hart
// on the expected ID. Each IP raises one of its interrupts, then SW sees MIP.MEIP set, claims the
// source, clears it at the IP, completes the claim and sees MEIP clear. One source also goes
// through the supervisor context and MIP.SEIP, as the source wiring into the PLIC is shared by
// both contexts, and then through a machine external interrupt trap taken by the hart.
// On the UVM testbench, which drives ethernet_irq_i, SW walks the Ethernet source as well.

#include "builtin.h"
#include "hal/dv.h"
#include "hal/hart.h"
#include "hal/mailbox.h"
#include "hal/mmio.h"
#include "hal/mocha.h"
#include "hal/mocha_irq.h"
#include "hal/plic.h"
#include "hal/uart.h"
#include "runtime/print.h"
#include "test_framework/dv_log.h"
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

enum : size_t {
    // Polls that bound every wait for an external interrupt to set, clear or trap
    irq_poll_count = 100u,
    // PLIC interrupt IDs, so the most claims a drain can need
    plic_source_count = 32u,
};

static const enum interrupt external_interrupts =
    interrupt_machine_external | interrupt_supervisor_external;

// PLIC inputs whose state the test does not own: the Ethernet MAC drives ID 31 on the FPGA. Only the
// UVM testbench lets the test drive it, see ethernet_irq_drive().
static uint32_t unowned_sources = mocha_system_irq_ethernet;

// How an IP enables, raises, reports and clears its interrupt 'intr'. The clear leaves the
// interrupt enabled, so a clear that does not take keeps the PLIC input high.
struct irq_source_ops {
    void (*enable)(volatile void *dev, uint32_t intr);
    void (*raise)(volatile void *dev, uint32_t intr);
    bool (*pending)(volatile void *dev, uint32_t intr);
    void (*clear)(volatile void *dev, uint32_t intr);
    void (*disable)(volatile void *dev, uint32_t intr);
};

// A PLIC source and the IP interrupt that drives it
struct irq_source {
    const char *name;
    enum mocha_system_irq irq;
    volatile void *dev;
    uint32_t intr;
    const struct irq_source_ops *ops;
};

// The PLIC context of one privilege mode and the MIP bit it drives
struct plic_target {
    const char *name;
    const char *other_name;
    enum interrupt mip;
    void (*enable_set)(plic_t plic, enum mocha_system_irq intr_set);
    void (*enable_clear)(plic_t plic, enum mocha_system_irq intr_set);
    enum mocha_system_irq (*claim)(plic_t plic);
    void (*complete)(plic_t plic, enum mocha_system_irq intr);
};

static const struct plic_target machine_target = {
    .name = "MEIP",
    .other_name = "SEIP",
    .mip = interrupt_machine_external,
    .enable_set = plic_machine_interrupt_enable_set,
    .enable_clear = plic_machine_interrupt_enable_clear,
    .claim = plic_machine_interrupt_claim,
    .complete = plic_machine_interrupt_complete,
};

static const struct plic_target supervisor_target = {
    .name = "SEIP",
    .other_name = "MEIP",
    .mip = interrupt_supervisor_external,
    .enable_set = plic_supervisor_interrupt_enable_set,
    .enable_clear = plic_supervisor_interrupt_enable_clear,
    .claim = plic_supervisor_interrupt_claim,
    .complete = plic_supervisor_interrupt_complete,
};

// INTR_STATE, INTR_ENABLE and INTR_TEST open the register map of every comportable IP
struct intr_regs {
    uint32_t state;
    uint32_t enable;
    uint32_t test;
};

static void intr_test_enable(volatile void *dev, uint32_t intr)
{
    volatile struct intr_regs *regs = dev;
    VOLATILE_WRITE(regs->enable, intr);
}

static void intr_test_raise(volatile void *dev, uint32_t intr)
{
    volatile struct intr_regs *regs = dev;
    VOLATILE_WRITE(regs->test, intr);
}

static bool intr_test_pending(volatile void *dev, uint32_t intr)
{
    volatile struct intr_regs *regs = dev;
    return (VOLATILE_READ(regs->state) & intr) != 0u;
}

static void intr_test_clear(volatile void *dev, uint32_t intr)
{
    volatile struct intr_regs *regs = dev;
    VOLATILE_WRITE(regs->state, intr);
}

static void intr_test_disable(volatile void *dev, uint32_t intr)
{
    volatile struct intr_regs *regs = dev;
    (void)intr;
    VOLATILE_WRITE(regs->enable, 0u);
}

static const struct irq_source_ops intr_test_ops = {
    .enable = intr_test_enable,
    .raise = intr_test_raise,
    .pending = intr_test_pending,
    .clear = intr_test_clear,
    .disable = intr_test_disable,
};

// The mailbox has no INTR_TEST: one word written over a zero write threshold raises its write
// threshold interrupt instead. Flushing the word removes the trigger condition before the
// acknowledge. The mailbox HAL makes every access volatile itself and takes a plain handle.
static void mailbox_irq_enable(volatile void *dev, uint32_t intr)
{
    mailbox_t mailbox = (mailbox_t)dev;
    (void)intr;
    mailbox_set_thresholds(mailbox, 0u, 0u);
    mailbox_set_irq(mailbox, false, false, true);
}

static void mailbox_irq_raise(volatile void *dev, uint32_t intr)
{
    (void)intr;
    mailbox_write((mailbox_t)dev, 0u);
}

static bool mailbox_irq_pending(volatile void *dev, uint32_t intr)
{
    return (mailbox_get_pending_irq((mailbox_t)dev) & intr) != 0u;
}

static void mailbox_irq_clear(volatile void *dev, uint32_t intr)
{
    mailbox_t mailbox = (mailbox_t)dev;
    (void)intr;
    mailbox_w_flush(mailbox);
    mailbox_ack_irq(mailbox, false, false, true);
}

static void mailbox_irq_disable(volatile void *dev, uint32_t intr)
{
    (void)intr;
    mailbox_set_irq((mailbox_t)dev, false, false, false);
}

static const struct irq_source_ops mailbox_ops = {
    .enable = mailbox_irq_enable,
    .raise = mailbox_irq_raise,
    .pending = mailbox_irq_pending,
    .clear = mailbox_irq_clear,
    .disable = mailbox_irq_disable,
};

// The UART 16550 has no INTR_TEST either: one byte sent to itself in system loopback raises its
// received data available interrupt, and reading the byte back clears it. The raise waits for the
// console to go idle and leaves loopback once the byte arrives, so no print lands in the RX FIFO.
// System loopback holds the TX pin high, so the byte never reaches the console.
static void uart_irq_enable(volatile void *dev, uint32_t intr)
{
    (void)intr;
    uart_interrupt_enable_set((uart_t)dev, uart_ier_erbfi);
}

static void uart_irq_raise(volatile void *dev, uint32_t intr)
{
    uart_t uart = (uart_t)dev;
    (void)intr;
    uart_wait_for(uart, uart_lsr_temt);
    uart_loopback_set(uart, true);
    uart_out(uart, 'U');
    uart_wait_for(uart, uart_lsr_dr);
    uart_loopback_set(uart, false);
}

static bool uart_irq_pending(volatile void *dev, uint32_t intr)
{
    uart_t uart = (uart_t)dev;
    const uart_iir iir = VOLATILE_READ(uart->iir);
    return !iir.intr_pending && iir.intr_id == intr;
}

static void uart_irq_clear(volatile void *dev, uint32_t intr)
{
    uart_t uart = (uart_t)dev;
    (void)intr;
    (void)VOLATILE_READ(uart->rbr);
}

static void uart_irq_disable(volatile void *dev, uint32_t intr)
{
    (void)intr;
    uart_interrupt_enable_clear((uart_t)dev, uart_ier_erbfi);
}

static const struct irq_source_ops uart_ops = {
    .enable = uart_irq_enable,
    .raise = uart_irq_raise,
    .pending = uart_irq_pending,
    .clear = uart_irq_clear,
    .disable = uart_irq_disable,
};

// The UVM testbench drives ethernet_irq_i in place of the Ethernet MAC. SW asks for each level in a
// DV log message that also gives the address of a word in SRAM, which the D-cache does not hold.
// The testbench drives the level, then writes it to that word, which stands in for the state of
// the interrupt at an IP.
static void ethernet_irq_drive(volatile void *dev, bool level)
{
    volatile uint64_t *level_word = dev;

    DV_LOG_INFO("Drive ethernet_irq_i to %d, then write it to 0x%x", level,
                (uint32_t)(uintptr_t)dev);
    for (size_t i = 0u; i < irq_poll_count && *level_word != (uint64_t)level; i++) {
    }
}

// No IP sits between the testbench and the PLIC, so there is nothing to enable or disable
static void ethernet_irq_no_ip(volatile void *dev, uint32_t intr)
{
    (void)dev;
    (void)intr;
}

static void ethernet_irq_raise(volatile void *dev, uint32_t intr)
{
    (void)intr;
    ethernet_irq_drive(dev, true);
}

static bool ethernet_irq_pending(volatile void *dev, uint32_t intr)
{
    (void)intr;
    return *(volatile uint64_t *)dev != 0u;
}

static void ethernet_irq_clear(volatile void *dev, uint32_t intr)
{
    (void)intr;
    ethernet_irq_drive(dev, false);
}

static const struct irq_source_ops ethernet_ops = {
    .enable = ethernet_irq_no_ip,
    .raise = ethernet_irq_raise,
    .pending = ethernet_irq_pending,
    .clear = ethernet_irq_clear,
    .disable = ethernet_irq_no_ip,
};

static uint32_t plic_pending_read(plic_t plic)
{
    return VOLATILE_READ(plic->ip);
}

static bool mip_wait(enum interrupt mip, bool pending)
{
    for (size_t i = 0u; i < irq_poll_count; i++) {
        if (hart_interrupt_any_pending(mip) == pending) {
            return true;
        }
    }
    return false;
}

// Claim and complete what a failed step left pending at the PLIC. A misrouted source stays pending
// with nothing enabled to claim it, and would fail every later step.
static void plic_drain(uart_t console, plic_t plic, const struct plic_target *target)
{
    const enum mocha_system_irq pending = (enum mocha_system_irq)plic_pending_read(plic);

    target->enable_set(plic, pending);
    for (size_t i = 0u; i < plic_source_count; i++) {
        enum mocha_system_irq claimed = target->claim(plic);
        if (claimed == mocha_system_irq_invalid) {
            break;
        }
        target->complete(plic, claimed);
    }
    target->enable_clear(plic, pending);

    uint32_t left = plic_pending_read(plic);
    if (left != 0u) {
        uprintf(console, "PLIC pending 0x%x after the drain\n", left);
    }
}

// Clear and disable 'src' after a step that failed before its claim, and drain the PLIC
static void irq_abort(uart_t console, plic_t plic, const struct irq_source *src,
                      const struct plic_target *target)
{
    src->ops->clear(src->dev, src->intr);
    src->ops->disable(src->dev, src->intr);
    target->enable_clear(plic, src->irq);
    plic_drain(console, plic, target);
}

// Enable 'src' at its IP and in the PLIC context 'target', and return the PLIC pending bits in
// 'pending'. Enabling alone must not raise anything, so the raise that follows is what sets MIP.
// Every PLIC input the test owns must be low, so the raise is the only change to 'pending'.
static bool irq_enable_test(uart_t console, plic_t plic, const struct irq_source *src,
                            const struct plic_target *target, uint32_t *pending)
{
    target->enable_set(plic, src->irq);
    src->ops->enable(src->dev, src->intr);
    const bool mip_set_by_enable = mip_wait(external_interrupts, true);
    *pending = plic_pending_read(plic);
    if (src->ops->pending(src->dev, src->intr) || mip_set_by_enable ||
        (*pending & ~unowned_sources) != 0u) {
        uprintf(console, "%s: interrupt pending before the raise, PLIC pending 0x%x\n", src->name,
                *pending);
        return false;
    }
    return true;
}

// Check that the clear at the IP took while the interrupt is still enabled and that nothing
// pends again after the complete, then disable 'src'
static bool irq_clear_test(uart_t console, plic_t plic, const struct irq_source *src,
                           const struct plic_target *target)
{
    bool passed = true;

    if (src->ops->pending(src->dev, src->intr)) {
        uprintf(console, "%s: still pending at the IP after the clear\n", src->name);
        passed = false;
    }
    if (!mip_wait(target->mip, false)) {
        uprintf(console, "%s: %s still set after the complete\n", src->name, target->name);
        passed = false;
    }
    if (plic_interrupt_any_pending(plic, src->irq)) {
        uprintf(console, "%s: pending again at the PLIC after the clear\n", src->name);
        passed = false;
    }
    src->ops->disable(src->dev, src->intr);
    target->enable_clear(plic, src->irq);

    return passed;
}

// Raise 'src' at its IP and follow it through the PLIC context 'target' to the hart and back.
// The raise must add exactly 'src' to the PLIC pending bits, so a source wired to the wrong PLIC
// input or to two of them shows up as a wrong claim ID or as an extra pending bit.
static bool irq_delivery_test(uart_t console, plic_t plic, const struct irq_source *src,
                              const struct plic_target *target)
{
    uint32_t pending_before;
    bool passed = irq_enable_test(console, plic, src, target, &pending_before);

    src->ops->raise(src->dev, src->intr);
    if (!mip_wait(target->mip, true)) {
        uprintf(console, "%s: %s not set\n", src->name, target->name);
        passed = false;
    }
    if (!src->ops->pending(src->dev, src->intr)) {
        uprintf(console, "%s: not pending at the IP\n", src->name);
        passed = false;
    }
    if (hart_interrupt_any_pending(external_interrupts & ~target->mip)) {
        uprintf(console, "%s: %s set\n", src->name, target->other_name);
        passed = false;
    }
    const uint32_t pending_after = plic_pending_read(plic);
    if (pending_after != (pending_before | src->irq)) {
        uprintf(console, "%s: PLIC pending 0x%x, expected 0x%x\n", src->name, pending_after,
                pending_before | src->irq);
        passed = false;
    }

    // The claim alone must clear MIP while the source is still raised at its IP, so MIP follows
    // the PLIC output and no other path
    enum mocha_system_irq claimed = target->claim(plic);
    if (!mip_wait(target->mip, false)) {
        uprintf(console, "%s: %s still set after the claim\n", src->name, target->name);
        passed = false;
    }
    src->ops->clear(src->dev, src->intr);
    target->complete(plic, claimed);
    if (claimed != src->irq) {
        uprintf(console, "%s: claimed ID 0x%x, expected 0x%x\n", src->name,
                (unsigned int)ctz(claimed), (unsigned int)ctz(src->irq));
        passed = false;
    }

    passed &= irq_clear_test(console, plic, src, target);
    if (!passed) {
        plic_drain(console, plic, target);
    }
    return passed;
}

// The source test_interrupt_handler serves while 'trap_armed' is set, and what it did. A copy of
// the source, so no global holds a pointer into the stack.
static struct irq_source trap_source;
static volatile bool trap_armed = false;
static volatile bool trap_taken = false;
static volatile bool trap_claim_cleared_meip = false;
static volatile enum mocha_system_irq trap_claimed = mocha_system_irq_none;

// Take a machine external interrupt trap for 'trap_source': claim it, see MEIP clear before the
// IP clear, then clear it at its IP and complete it. Any other interrupt, or a second trap, aborts
// the test.
bool test_interrupt_handler(enum interrupt interrupt)
{
    plic_t plic = mocha_system_plic();

    if (interrupt != interrupt_machine_external || !trap_armed || trap_taken) {
        return false;
    }
    trap_claimed = plic_machine_interrupt_claim(plic);
    trap_claim_cleared_meip = mip_wait(interrupt_machine_external, false);
    trap_source.ops->clear(trap_source.dev, trap_source.intr);
    plic_machine_interrupt_complete(plic, trap_claimed);
    trap_taken = true;
    return true;
}

// Raise 'src' with interrupts masked at the hart and see MIP.MEIP set, then unmask machine
// external interrupts alone, so the hart takes the trap and test_interrupt_handler serves it
static bool irq_trap_test(uart_t console, plic_t plic, const struct irq_source *src)
{
    uint32_t pending_before;
    bool passed = true;

    if (!irq_enable_test(console, plic, src, &machine_target, &pending_before)) {
        irq_abort(console, plic, src, &machine_target);
        return false;
    }
    src->ops->raise(src->dev, src->intr);
    if (!mip_wait(interrupt_machine_external, true)) {
        uprintf(console, "%s: MEIP not set\n", src->name);
        irq_abort(console, plic, src, &machine_target);
        return false;
    }

    const enum interrupt saved_mie = hart_interrupt_enable_get();
    size_t waits = 0u;

    trap_source = *src;
    trap_armed = true;
    hart_interrupt_enable_write(interrupt_machine_external);
    (void)hart_global_interrupt_enable_set(true);
    while (!trap_taken && waits < irq_poll_count) {
        waits++;
    }
    (void)hart_global_interrupt_enable_set(false);
    hart_interrupt_enable_write(saved_mie);
    trap_armed = false;

    if (!trap_taken) {
        uprintf(console, "%s: no machine external interrupt trap\n", src->name);
        irq_abort(console, plic, src, &machine_target);
        return false;
    }
    if (trap_claimed != src->irq) {
        uprintf(console, "%s: trap claimed ID 0x%x, expected 0x%x\n", src->name,
                (unsigned int)ctz(trap_claimed), (unsigned int)ctz(src->irq));
        passed = false;
    }
    if (!trap_claim_cleared_meip) {
        uprintf(console, "%s: MEIP still set after the claim in the trap\n", src->name);
        passed = false;
    }

    passed &= irq_clear_test(console, plic, src, &machine_target);
    if (!passed) {
        plic_drain(console, plic, &machine_target);
    }
    return passed;
}

bool test_main(uart_t console)
{
    plic_t plic = mocha_system_plic();

    // Each comportable IP raises an event-type interrupt that its default configuration never
    // raises by itself, so INTR_STATE clears with a write-1. Bit 0 is the spi_host error, GPIO 0
    // and the pwrmgr wakeup, which their HAL headers do not name.
    const struct irq_source sources[] = {
        { "entropy_src", mocha_system_irq_entropy_src, mocha_system_entropy_src(),
          entropy_src_intr_es_fatal_err, &intr_test_ops },
        { "spi_host", mocha_system_irq_spi_host, mocha_system_spi_host(), 1u << 0, &intr_test_ops },
        { "i2c", mocha_system_irq_i2c, mocha_system_i2c(), i2c_intr_unexp_stop, &intr_test_ops },
        { "spi_device", mocha_system_irq_spi_device, mocha_system_spi_device(),
          1u << SPI_DEVICE_INTR_UPLOAD_PAYLOAD_OVERFLOW, &intr_test_ops },
        { "uart", mocha_system_irq_uart, console, uart_intr_id_received_data_available, &uart_ops },
        { "gpio", mocha_system_irq_gpio, mocha_system_gpio(), 1u << 0, &intr_test_ops },
        { "pwrmgr", mocha_system_irq_pwrmgr, mocha_system_pwrmgr(), 1u << 0, &intr_test_ops },
        { "mailbox", mocha_system_irq_mailbox, mocha_system_mailbox(), MAILBOX_IRQ_WTIRQ_MASK,
          &mailbox_ops },
    };
    // The level word of ethernet_irq_drive() is the first word of SRAM, which the boot ROM only
    // reads while it boots. SRAM starts undefined, so the walk clears the word first.
    const struct irq_source ethernet = { "ethernet", mocha_system_irq_ethernet, mocha_system_sram(),
                                         0u, &ethernet_ops };
    const bool walk_ethernet = DEV_READ(&mocha_system_dv_window()->hw_id) == dv_hwid_sim_uvm;
    enum mocha_system_irq walked_sources = mocha_system_irq_none;
    bool passed = true;

    for (size_t i = 0u; i < ARRAY_LEN(sources); i++) {
        walked_sources |= sources[i].irq;
    }
    if (walk_ethernet) {
        walked_sources |= ethernet.irq;
        unowned_sources = mocha_system_irq_none;
        *(volatile uint64_t *)ethernet.dev = 0u;
    }

    // Poll MIP with interrupts off at the hart, so a delivered interrupt only traps in
    // irq_trap_test. A read of MIP.SEIP returns the OR of its software-writable bit and the PLIC
    // output, so clear the software bit.
    (void)hart_global_interrupt_enable_set(false);
    hart_interrupt_clear(interrupt_supervisor_external);

    plic_init(plic);
    plic_interrupt_priority_write(plic, walked_sources, 1u);
    plic_machine_priority_threshold_write(plic, 0u);
    plic_supervisor_priority_threshold_write(plic, 0u);

    for (size_t i = 0u; i < ARRAY_LEN(sources); i++) {
        passed &= irq_delivery_test(console, plic, &sources[i], &machine_target);
    }
    if (walk_ethernet) {
        passed &= irq_delivery_test(console, plic, &ethernet, &machine_target);
    }
    passed &= irq_delivery_test(console, plic, &sources[0], &supervisor_target);
    passed &= irq_trap_test(console, plic, &sources[0]);

    return passed;
}
