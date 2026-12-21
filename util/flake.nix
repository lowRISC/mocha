# Copyright lowRISC and contributors (COSMIC project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
{
  description = "Minimal flake for programming CHERI Mocha onto an FPGA. Mocha is a secure enclave reference design and is part of the COSMIC project.";
  inputs = {
    lowrisc-nix.url = "github:lowRISC/lowrisc-nix";

    nixpkgs.follows = "lowrisc-nix/nixpkgs";
    flake-utils.follows = "lowrisc-nix/flake-utils";
    ftditool = {
      url = "github:lowRISC/ftditool?ref=v0.5.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  nixConfig = {
    extra-substituters = ["https://nix-cache.lowrisc.org/public/"];
    extra-trusted-public-keys = ["nix-cache.lowrisc.org-public-1:O6JLD0yXzaJDPiQW1meVu32JIDViuaPtGDfjlOopU7o="];
  };

  outputs = {
    nixpkgs,
    flake-utils,
    ...
  } @ inputs: let
    system_outputs = system: let
      pkgs = import nixpkgs {inherit system;};
      python312 = pkgs.python312.withPackages (ps: [ps.pyserial]);

      ftditool-cli = inputs.ftditool.packages.${system}.default;

      bitstream-load = pkgs.writeShellApplication {
        name = "bitstream-load";
        runtimeInputs = [pkgs.openfpgaloader];
        text = ''
          openFPGALoader -b genesys2 "$1"
        '';
      };

      fpga-runner = pkgs.writeShellApplication {
        name = "fpga-runner";
        runtimeInputs = [python312 ftditool-cli];
        text = ''
          python3 fpga_runner.py "$@"
        '';
      };
    in {
      formatter = pkgs.alejandra;
      apps = {
        bitstream-load = flake-utils.lib.mkApp {
          drv = bitstream-load;
        };
        fpga-runner = flake-utils.lib.mkApp {
          drv = fpga-runner;
        };
      };
    };
  in
    flake-utils.lib.eachDefaultSystem system_outputs;
}
