# Copyright lowRISC and contributors (COSMIC project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# The TestRIG tools the CVA6 TestRIG testbench runs against, built from the vendored sources in
# hw/vendor/dv.
{pkgs}: let
  hs = pkgs.haskell.lib;
  haskellPackages = pkgs.haskellPackages.override {
    overrides = self: super: {
      # Only its test suite needs tasty-test-reporter, which nixpkgs marks broken, and its bounds
      # predate the Diff and text versions in nixpkgs.
      pretty-diff = hs.doJailbreak (hs.dontCheck (super.pretty-diff.override {tasty-test-reporter = null;}));
    };
  };
in {
  # QuickCheckVEngine: generates the tests and compares the two RVFI traces.
  qcvengine = hs.justStaticExecutables (hs.doJailbreak (hs.dontCheck
    (haskellPackages.callCabal2nix "QCVEngine" ../hw/vendor/dv/qcvengine {})));

  # The Sail CHERI RISC-V model, built as an RVFI-DII server. The wrapper makes its misa match
  # mocha's CVA6: B set, V clear, and not writable.
  sail-cheri-riscv-rvfi = pkgs.stdenv.mkDerivation {
    pname = "sail-cheri-riscv-rvfi";
    version = "0";
    src = ../hw/vendor/dv/sail-cheri-riscv;
    nativeBuildInputs = [pkgs.ocamlPackages.sail pkgs.z3 pkgs.makeWrapper];
    buildInputs = [pkgs.gmp pkgs.zlib];
    buildPhase = ''
      make ARCH=RV64 c_emulator/cheri_riscv_rvfi_RV64 -j$NIX_BUILD_CORES
    '';
    installPhase = ''
      install -Dm755 c_emulator/cheri_riscv_rvfi_RV64 $out/bin/cheri_riscv_rvfi_RV64
      wrapProgram $out/bin/cheri_riscv_rvfi_RV64 \
        --add-flags "--enable-bitmanip --disable-vector-ext --disable-writable-misa"
    '';
  };
}
