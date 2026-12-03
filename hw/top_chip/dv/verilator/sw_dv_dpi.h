// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
#ifndef MOCHA_HW_TOP_CHIP_DV_VERILATOR_SW_DV_DPI_H_
#define MOCHA_HW_TOP_CHIP_DV_VERILATOR_SW_DV_DPI_H_

//
// Verilator-side implementation of the SW-DV window services that the UVM testbench gets from
// `sw_logger_if` and the UVM report server: decoding the DV_LOG_* stream written to
// SW_DV_LOG_ADDR, and turning a SW pass/fail verdict into the simulator exit status.
//

#include <cstdint>
#include <map>
#include <string>
#include <vector>

#include "dpi_memutil.h"
#include "sim_ctrl_extension.h"

// One DV_LOG_* call site, as described by its `log_fields_t` entry in the `.logs.fields` ELF
// section. Mirrors the fields that `extract_sw_logs.py` writes into the `.logs.txt` database read
// by `sw_logger_if`, except that the format string is kept verbatim for printf rather than being
// rewritten for `$sformatf`.
struct SwLogEntry {
  uint32_t    severity;
  std::string file;
  uint32_t    line;
  uint32_t    nargs;
  std::string format;
};

// Decodes the SW-DV log stream. The SW writes the address of a `log_fields_t` entry followed by
// one 32-bit word per format argument, so the class holds a small state machine that prints an
// entry once all its arguments have arrived. An error or fatal log fails the simulation, matching
// the UVM flow where `uvm_error`/`uvm_fatal` fail the test.
class SwLogger : public SimCtrlExtension {
 public:
  static SwLogger &GetInstance();

  // Harvest the log database out of an ELF that libelf has already opened. Called for every ELF
  // loaded with `-E`; an image built without any DV_LOG_* call site contributes nothing.
  void LoadFromElf(Elf *elf_file);

  // Consume one word written by the SW to SW_DV_LOG_ADDR.
  void Write(uint32_t data);

  // Drop a half-collected entry, called when the DUT is reset.
  void Reset();

  // Declared in SimCtrlExtension
  void PostExec() override;

 private:
  SwLogger() = default;

  // A loadable ELF section, kept so that string arguments and the `file`/`format` fields can be
  // read back by address.
  struct Section {
    uint64_t             addr;
    std::vector<uint8_t> data;
  };

  // Read the NUL-terminated string at `addr`. Returns false if `addr` falls outside every section
  // that was harvested, which is how a bogus %s argument shows up.
  bool ReadString(uint64_t addr, std::string *out) const;

  // Substitute `args` into the entry's format string.
  std::string FormatEntry(const SwLogEntry &entry,
                          const std::vector<uint32_t> &args) const;

  void PrintEntry(const SwLogEntry &entry, const std::vector<uint32_t> &args);

  std::vector<Section> sections_;
  // Keyed by the low 32 bits of the entry address, which is what dv_log_write() writes.
  std::map<uint32_t, SwLogEntry> entries_;

  const SwLogEntry     *pending_ = nullptr;
  std::vector<uint32_t> args_;

  bool error_seen_ = false;
  bool warned_unknown_ = false;
};

// A DpiMemUtil that also feeds the SW log database from every ELF it loads. `-E` is the only way
// the Verilator flow gets an ELF, so hooking the load is enough to pick up the database without a
// second command-line switch or a separate build step.
class MochaMemUtil : public DpiMemUtil {
 protected:
  void OnElfLoaded(Elf *elf_file) override;
};

#endif  // MOCHA_HW_TOP_CHIP_DV_VERILATOR_SW_DV_DPI_H_
