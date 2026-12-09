// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#pragma once

#include <cstdint>

namespace TestRIG {

// The file in the working directory that the listening port is written to.
constexpr const char* PORT_FILE = "testrig_port";

// The layout of this must match the layout of the testrig_rvfi_exec_pkt_t
// structure in testrig_dpi.svh. WARNING: The fields listed here are in reverse
// order compared to SystemVerilog. Byte offsets are given in brackets.
struct RVFI_DII_Execution_Packet {
  // [0-7] Instruction number.
  std::uint64_t rvfi_order : 64;
  // [8-15] PC of this instruction.
  std::uint64_t rvfi_pc_rdata : 64;
  // [16-23] Next PC: PC + 4, or the jump or trap target.
  std::uint64_t rvfi_pc_wdata : 64;
  // [24-31] Instruction word.
  std::uint64_t rvfi_insn : 64;
  // [32-47] Values read from rs1 and rs2; 0 if the register is x0.
  std::uint64_t rvfi_rs1_data : 64;
  std::uint64_t rvfi_rs2_data : 64;
  // [48-55] Value written to rd; 0 if rd is x0.
  std::uint64_t rvfi_rd_wdata : 64;
  // [56-63] Memory access byte address; 0 if unused.
  std::uint64_t rvfi_mem_addr : 64;
  // [64-71] Data read from mem_addr, before any write.
  std::uint64_t rvfi_mem_rdata : 64;
  // [72-79] Data written to memory.
  std::uint64_t rvfi_mem_wdata : 64;
  // [80-81] Valid bytes read and written; 0 if unused.
  std::uint8_t rvfi_mem_rmask : 8;
  std::uint8_t rvfi_mem_wmask : 8;
  // [82-83] Source register addresses; arbitrary when unused.
  std::uint8_t rvfi_rs1_addr : 8;
  std::uint8_t rvfi_rs2_addr : 8;
  // [84] Destination register address; 0 if unused.
  std::uint8_t rvfi_rd_addr : 8;
  // [85] Set if the instruction traps.
  std::uint8_t rvfi_trap : 8;
  // [86] Set on the last packet before the core halts.
  std::uint8_t rvfi_halt : 8;
  // [87] Set on the first instruction of a trap handler.
  std::uint8_t rvfi_intr : 8;
};

struct RVFI_DII_Instruction_Packet {
  // [0-3] Instruction word; the lower 16 bits may be a compressed instruction.
  std::uint32_t dii_insn : 32;
  // [4-5] Injection time. The difference to the previous packet's time is a delay before
  // injecting this instruction.
  std::uint16_t dii_time : 16;
  // [6] Command, for example an instruction or a reset.
  std::uint8_t dii_cmd : 8;
  // [7]
  std::uint8_t padding : 8;
};

class Connection {
  private:
    int listen_fd = -1;
    int conn_fd = -1;
    bool closed = false;

  public:
    Connection();

    // Waits up to timeout_ms for the next packet, accepting TestRIG's connection first if needed.
    bool get_next_instruction(RVFI_DII_Instruction_Packet& instruction_pkt,
      std::uint32_t timeout_ms);
    void put_execution(RVFI_DII_Execution_Packet& execution_pkt);
    // True once a client that had connected has disconnected.
    bool is_closed() const { return closed; }
};

}; // namespace TestRIG
