// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#include "sw_dv_dpi.h"

#include <cctype>
#include <cstdio>
#include <cstring>
#include <gelf.h>
#include <iostream>
#include <libelf.h>

#include "verilator_sim_ctrl.h"

namespace {

// Name of the ELF section holding the log_fields_t entries, as placed by sw/device/lib/boot/
// mocha.ld. Its first word is the section load address.
const char kLogsSection[] = ".logs.fields";

// Capability relocations, present on CHERI images only. Each entry is five 64-bit words:
// (location, object, offset, size, perms). The resolved target address is object + offset.
const char kCapRelocsSection[] = "__cap_relocs";
const size_t kCapRelocSize = 40;

// Severity values, matching enum dv_log_severity in sw/device/lib/test_framework/dv_log.h.
enum SwLogSeverity {
  kSwLogInfo = 0,
  kSwLogWarning = 1,
  kSwLogError = 2,
  kSwLogFatal = 3,
};

const char *SeverityName(uint32_t severity) {
  switch (severity) {
    case kSwLogInfo:
      return "SW_LOG_INFO";
    case kSwLogWarning:
      return "SW_LOG_WARNING";
    case kSwLogError:
      return "SW_LOG_ERROR";
    case kSwLogFatal:
      return "SW_LOG_FATAL";
    default:
      return "SW_LOG_UNKNOWN";
  }
}

// Read a little-endian unsigned value of `size` bytes. RISC-V images are always little-endian, and
// reading byte by byte keeps the result independent of the host.
uint64_t ReadLe(const uint8_t *data, size_t size) {
  uint64_t value = 0;
  for (size_t i = 0; i < size; ++i) {
    value |= static_cast<uint64_t>(data[i]) << (8 * i);
  }
  return value;
}

// Keep only the hierarchy under sw/, matching prune_filename() in extract_sw_logs.py so that a
// Verilator log line carries the same file name as the equivalent UVM one.
std::string PruneFilename(const std::string &filename) {
  size_t index = filename.find("sw/device");
  return (index == std::string::npos) ? filename : filename.substr(index);
}

// Read a whole section into a flat byte vector. libelf hands the contents over in one or more
// chunks, each carrying its offset within the section.
std::vector<uint8_t> ReadSectionData(Elf_Scn *scn, size_t size) {
  std::vector<uint8_t> bytes(size, 0);
  Elf_Data *chunk = nullptr;
  while ((chunk = elf_getdata(scn, chunk)) != nullptr) {
    if (chunk->d_buf == nullptr) {
      continue;
    }
    size_t end = chunk->d_off + chunk->d_size;
    if (end > bytes.size()) {
      bytes.resize(end, 0);
    }
    memcpy(bytes.data() + chunk->d_off, chunk->d_buf, chunk->d_size);
  }
  return bytes;
}

}  // namespace

SwLogger &SwLogger::GetInstance() {
  static SwLogger instance;
  return instance;
}

void SwLogger::LoadFromElf(Elf *elf_file) {
  size_t shstrndx;
  if (elf_getshdrstrndx(elf_file, &shstrndx) != 0) {
    std::cerr << "SW logger: cannot read the ELF section name table: "
              << elf_errmsg(-1) << std::endl;
    return;
  }

  std::vector<uint8_t> logs_data;
  std::vector<uint8_t> cap_relocs_data;
  uint64_t logs_addr = 0;
  uint64_t logs_align = 0;

  // First pass: keep every loadable section so that strings can be read back by address, and pick
  // out the two sections describing the log database. Only allocated sections are kept: a section
  // that is not part of the image, such as .comment, sits at address 0 and would otherwise answer
  // for any low address a stray %s argument happens to hold. Debug sections are skipped for the
  // same reason.
  Elf_Scn *scn = nullptr;
  while ((scn = elf_nextscn(elf_file, scn)) != nullptr) {
    GElf_Shdr shdr;
    if (gelf_getshdr(scn, &shdr) != &shdr || shdr.sh_type != SHT_PROGBITS ||
        (shdr.sh_flags & SHF_ALLOC) == 0) {
      continue;
    }

    const char *name = elf_strptr(elf_file, shstrndx, shdr.sh_name);
    std::string section_name = (name == nullptr) ? "" : name;
    if (section_name.compare(0, 6, ".debug") == 0 ||
        section_name.compare(0, 6, "__llvm") == 0) {
      continue;
    }

    if (section_name == kLogsSection) {
      logs_data = ReadSectionData(scn, shdr.sh_size);
      logs_addr = shdr.sh_addr;
      logs_align = shdr.sh_addralign;
      continue;
    }

    std::vector<uint8_t> data = ReadSectionData(scn, shdr.sh_size);
    if (section_name == kCapRelocsSection) {
      cap_relocs_data = data;
    }

    sections_.push_back({shdr.sh_addr, std::move(data)});
  }

  // A CHERI image stores the file and format pointers as capabilities, which forces 16-byte
  // alignment on the section. The static image holds only a placeholder in each capability slot,
  // so the real target address has to come from __cap_relocs.
  const bool is_cheri = logs_align >= 16;
  const bool is_64bit = gelf_getclass(elf_file) == ELFCLASS64;

  // log_fields_t binary layout, mirroring extract_sw_logs.py. Severity is at offset 0 in all
  // three layouts, so it needs no offset of its own.
  size_t header_size, entry_size, file_off, line_off, nargs_off, format_off, ptr_size;
  if (is_cheri) {
    header_size = 16;
    entry_size = 64;
    file_off = 0x10;
    line_off = 0x20;
    nargs_off = 0x24;
    format_off = 0x30;
    ptr_size = 16;  // capability slots, read through cap_relocs rather than out of the image
  } else if (is_64bit) {
    header_size = 8;
    entry_size = 32;
    file_off = 8;
    line_off = 16;
    nargs_off = 20;
    format_off = 24;
    ptr_size = 8;
  } else {
    header_size = 4;
    entry_size = 20;
    file_off = 4;
    line_off = 8;
    nargs_off = 12;
    format_off = 16;
    ptr_size = 4;
  }

  if (logs_data.size() <= header_size) {
    // Every image linked with mocha.ld carries the section header word, but only an image that
    // uses the DV_LOG_* macros carries any entry behind it.
    return;
  }

  std::map<uint64_t, uint64_t> cap_relocs;
  for (size_t off = 0; off + kCapRelocSize <= cap_relocs_data.size();
       off += kCapRelocSize) {
    const uint8_t *entry = cap_relocs_data.data() + off;
    uint64_t location = ReadLe(entry, 8);
    uint64_t object = ReadLe(entry + 8, 8);
    uint64_t offset = ReadLe(entry + 16, 8);
    cap_relocs[location] = object + offset;
  }

  // Runtime address of the first entry. On a CHERI image the header words are the capability
  // alignment padding rather than a load address, so the section address is used directly.
  uint64_t logs_offset =
      is_cheri ? logs_addr : ReadLe(logs_data.data(), header_size);

  size_t num_logs = (logs_data.size() - header_size) / entry_size;
  size_t num_loaded = 0;
  for (size_t i = 0; i < num_logs; ++i) {
    size_t start = header_size + i * entry_size;
    const uint8_t *entry = logs_data.data() + start;

    uint64_t file_addr, format_addr;
    if (is_cheri) {
      auto file_it = cap_relocs.find(logs_addr + start + file_off);
      auto format_it = cap_relocs.find(logs_addr + start + format_off);
      if (file_it == cap_relocs.end() || format_it == cap_relocs.end()) {
        std::cerr << "SW logger: no capability relocation for the log entry at 0x"
                  << std::hex << (logs_addr + start) << std::dec
                  << ", skipping it." << std::endl;
        continue;
      }
      file_addr = file_it->second;
      format_addr = format_it->second;
    } else {
      file_addr = ReadLe(entry + file_off, ptr_size);
      format_addr = ReadLe(entry + format_off, ptr_size);
    }

    SwLogEntry log;
    log.severity = static_cast<uint32_t>(ReadLe(entry, 4));
    log.line = static_cast<uint32_t>(ReadLe(entry + line_off, 4));
    log.nargs = static_cast<uint32_t>(ReadLe(entry + nargs_off, 4));

    std::string text;
    log.file = ReadString(file_addr, &text) ? PruneFilename(text) : "";
    log.format = ReadString(format_addr, &text) ? text : "";

    entries_[static_cast<uint32_t>(logs_offset + start)] = log;
    num_loaded++;
  }

  std::cout << "SW logger: loaded " << num_loaded << " log entries from "
            << kLogsSection << "." << std::endl;
}

bool SwLogger::ReadString(uint64_t addr, std::string *out) const {
  for (const Section &section : sections_) {
    if (addr < section.addr || addr >= section.addr + section.data.size()) {
      continue;
    }
    size_t offset = addr - section.addr;
    const uint8_t *start = section.data.data() + offset;
    size_t max_len = section.data.size() - offset;
    size_t len = 0;
    while (len < max_len && start[len] != '\0') {
      len++;
    }
    out->assign(reinterpret_cast<const char *>(start), len);
    return true;
  }
  return false;
}

std::string SwLogger::FormatEntry(const SwLogEntry &entry,
                                  const std::vector<uint32_t> &args) const {
  std::string out;
  size_t arg_idx = 0;

  const std::string &fmt = entry.format;
  for (size_t i = 0; i < fmt.size();) {
    if (fmt[i] != '%') {
      out.push_back(fmt[i++]);
      continue;
    }
    if (i + 1 < fmt.size() && fmt[i + 1] == '%') {
      out.push_back('%');
      i += 2;
      continue;
    }

    // Rebuild the conversion for printf, keeping the flags, width and precision but dropping any
    // length modifier: dv_log_write() pushes every argument as a 32-bit word, so there is never a
    // wider value to print.
    size_t j = i + 1;
    std::string spec = "%";
    while (j < fmt.size() && strchr("-+ #0'", fmt[j]) != nullptr) {
      spec.push_back(fmt[j++]);
    }
    for (int field = 0; field < 2; field++) {
      if (field == 1) {
        if (j >= fmt.size() || fmt[j] != '.') {
          break;
        }
        spec.push_back(fmt[j++]);
      }
      if (j < fmt.size() && fmt[j] == '*') {
        // A runtime width or precision consumes an argument of its own.
        if (arg_idx < args.size()) {
          spec += std::to_string(static_cast<int32_t>(args[arg_idx++]));
        }
        j++;
      } else {
        while (j < fmt.size() && isdigit(static_cast<unsigned char>(fmt[j]))) {
          spec.push_back(fmt[j++]);
        }
      }
    }
    while (j < fmt.size() && strchr("hlLqjzt", fmt[j]) != nullptr) {
      j++;
    }
    if (j >= fmt.size()) {
      // A trailing '%' with nothing after it: reproduce the tail as it stands.
      out += fmt.substr(i);
      break;
    }

    char conv = fmt[j];
    bool takes_arg = strchr("diouxXcps", conv) != nullptr;
    if (takes_arg && arg_idx >= args.size()) {
      // Fewer arguments than the format asks for means the image and the log database disagree.
      // Show the conversion unexpanded rather than reading past the end of the argument list.
      out += fmt.substr(i, j + 1 - i);
      i = j + 1;
      continue;
    }

    char buf[1024];
    uint32_t value = takes_arg ? args[arg_idx++] : 0;
    switch (conv) {
      case 'd':
      case 'i':
        spec.push_back('d');
        snprintf(buf, sizeof(buf), spec.c_str(), static_cast<int32_t>(value));
        out += buf;
        break;
      case 'u':
      case 'o':
      case 'x':
      case 'X':
        spec.push_back(conv);
        snprintf(buf, sizeof(buf), spec.c_str(), value);
        out += buf;
        break;
      case 'c':
        spec.push_back('c');
        snprintf(buf, sizeof(buf), spec.c_str(), static_cast<int>(value & 0xff));
        out += buf;
        break;
      case 'p':
        snprintf(buf, sizeof(buf), "0x%08x", value);
        out += buf;
        break;
      case 's': {
        std::string text;
        if (!ReadString(value, &text)) {
          snprintf(buf, sizeof(buf), "%08x", value);
          text = buf;
        }
        spec.push_back('s');
        snprintf(buf, sizeof(buf), spec.c_str(), text.c_str());
        out += buf;
        break;
      }
      default:
        // Not a conversion this decoder knows: pass it through untouched.
        out += fmt.substr(i, j + 1 - i);
        break;
    }
    i = j + 1;
  }

  return out;
}

void SwLogger::PrintEntry(const SwLogEntry &entry,
                          const std::vector<uint32_t> &args) {
  std::cout << SeverityName(entry.severity) << " @ "
            << VerilatorSimCtrl::GetInstance().GetTime() / 2 << " cycles: ("
            << entry.file << ":" << entry.line << ") "
            << FormatEntry(entry, args) << std::endl;

  if (entry.severity == kSwLogError) {
    error_seen_ = true;
  } else if (entry.severity == kSwLogFatal) {
    error_seen_ = true;
    VerilatorSimCtrl::GetInstance().RequestStop(false);
  }
}

void SwLogger::Write(uint32_t data) {
  if (pending_ == nullptr) {
    auto it = entries_.find(data);
    if (it == entries_.end()) {
      if (!warned_unknown_) {
        std::cerr << "SW logger: no log entry at 0x" << std::hex << data
                  << std::dec
                  << ". Was the image loaded with -E, and built with logging?"
                  << std::endl;
        warned_unknown_ = true;
      }
      return;
    }

    args_.clear();
    if (it->second.nargs == 0) {
      PrintEntry(it->second, args_);
    } else {
      pending_ = &it->second;
    }
    return;
  }

  args_.push_back(data);
  if (args_.size() >= pending_->nargs) {
    const SwLogEntry *entry = pending_;
    pending_ = nullptr;
    PrintEntry(*entry, args_);
  }
}

void SwLogger::Reset() {
  pending_ = nullptr;
  args_.clear();
}

void SwLogger::PostExec() {
  if (error_seen_) {
    // Fail the run the way an unhandled uvm_error fails a UVM test.
    VerilatorSimCtrl::GetInstance().RequestStop(false);
  }
}

void MochaMemUtil::OnElfLoaded(Elf *elf_file) {
  SwLogger::GetInstance().LoadFromElf(elf_file);
}

extern "C" void mocha_sw_log_write(uint32_t data) {
  SwLogger::GetInstance().Write(data);
}

extern "C" void mocha_sw_log_reset() { SwLogger::GetInstance().Reset(); }
