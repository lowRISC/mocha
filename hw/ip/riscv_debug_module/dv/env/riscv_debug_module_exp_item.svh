// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// What the predictor expects of one observed access, or of the status pins. The fields used
// depend on m_kind.
class riscv_debug_module_exp_item extends uvm_object;
  `uvm_object_utils(riscv_debug_module_exp_item)

  exp_kind_e m_kind;

  // The check the scoreboard counts for it
  check_kind_e m_check;

  // The register or memory location, for reports
  string m_name;

  // The observed item the expectation is for: a DR scan, a DMI access, a transaction on the device
  // port or a system bus access
  jtag_item       m_dtm;
  jtag_dmi_item   m_dmi;
  axi_mon_item    m_dev;
  sba_access_item m_sba;

  // Whether the access must succeed: an OK DMI response, an OKAY AXI response, no sberror
  bit m_exp_ok;

  // Whether the access is a read, which also carries the values it may return and the bits of
  // them to check. A read that completes while a write changes the state may see the state before
  // or after the write, so it has one candidate per state.
  bit        m_is_read;
  bus_data_t m_candidates[$];
  bus_data_t m_mask;

  // The transaction a system bus access must give on the host port: its address, the number of
  // bytes and the strobes of a write on the lanes of the address, and the write data on them. It
  // starts no earlier than the DMI request that triggered it and completes no later than the
  // DMI access that reported it done.
  bit [63:0]                m_sba_addr;
  int unsigned              m_sba_bytes;
  bit [AxiMaxStrbWidth-1:0] m_sba_strb;
  bus_data_t                m_sba_wdata;
  realtime                  m_trigger_time;
  realtime                  m_done_time;

  // The sberror values a system bus access may report after an error response from the bus (debug
  // spec 0.13.2, 3.12.18)
  sba_access_err_e m_sba_bus_errors[$];

  // The expected status pins and, while a change is in flight, their values before it
  pins_val_t m_pins;
  pins_val_t m_pins_prev;
  bit        m_settling;

  // Standard SV/UVM methods
  extern function new(string name = "");
  extern function string convert2string();
endclass : riscv_debug_module_exp_item


function riscv_debug_module_exp_item::new(string name = "");
  super.new(name);
endfunction : new

function string riscv_debug_module_exp_item::convert2string();
  case (m_kind)
    ExpDtmRead, ExpDmi, ExpDevAccess: begin
      string candidates;

      foreach (m_candidates[i]) begin
        candidates = {candidates, $sformatf(" 0x%0h", m_candidates[i])};
      end
      return $sformatf("%0s %0s of %0s, expected %0s%0s", m_kind.name(),
                       m_is_read ? "read" : "write", m_name, m_exp_ok ? "OK" : "an error",
                       m_is_read ? $sformatf(" of%0s (mask 0x%0h)", candidates, m_mask) : "");
    end
    ExpSba: begin
      return $sformatf("SBA %0s of %0d bytes at 0x%0h", m_is_read ? "read" : "write",
                       m_sba_bytes, m_sba_addr);
    end
    ExpPins: begin
      return $sformatf("pins debug_req_o %0b ndmreset_req_o %0b debug_en_o %0b%0s",
                       m_pins.debug_req, m_pins.ndmreset_req, m_pins.debug_en_o,
                       m_settling ? $sformatf(" (or %0b %0b %0b before the change settles)",
                                              m_pins_prev.debug_req, m_pins_prev.ndmreset_req,
                                              m_pins_prev.debug_en_o) : "");
    end
    default: return m_kind.name();
  endcase
endfunction : convert2string
