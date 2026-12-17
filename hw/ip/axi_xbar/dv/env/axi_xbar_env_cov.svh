// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Functional coverage of the routes that the requests on the host ports take
class axi_xbar_env_cov extends uvm_subscriber #(axi_xbar_exp_item);
  `uvm_component_utils(axi_xbar_env_cov)

  // Each host port reaches each device port, and the decode error, in both directions
  covergroup route_cg with function sample(int unsigned host, int unsigned target, axi_dir_e dir);
    host_cp: coverpoint host {
      bins hosts[] = {[0:NumHosts-1]};
    }
    target_cp: coverpoint target {
      bins devices[]  = {[0:NumDevices-1]};
      bins decode_err = {NumDevices};
    }
    dir_cp: coverpoint dir;
    route_cross: cross host_cp, target_cp, dir_cp;
  endgroup : route_cg

  // Standard SV/UVM methods
  extern function new(string name, uvm_component parent);
  extern function void write(axi_xbar_exp_item t);
endclass : axi_xbar_env_cov


function axi_xbar_env_cov::new(string name, uvm_component parent);
  super.new(name, parent);
  route_cg = new();
endfunction : new

function void axi_xbar_env_cov::write(axi_xbar_exp_item t);
  route_cg.sample(t.m_host, t.m_decode_err ? NumDevices : t.m_device, t.m_dir);
endfunction : write
