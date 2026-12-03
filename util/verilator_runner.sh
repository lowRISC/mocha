#!/usr/bin/env -S bash -eux
# Copyright lowRISC and contributors (COSMIC project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

ROOT_DIR=$(dirname "$0")/..

# Output is left on stdout/stderr: ctest captures it and prints it for failing tests only, and the
# SW-DV log messages are the main thing a software engineer needs from a failed CI run.
$ROOT_DIR/build/lowrisc_mocha_top_chip_verilator_0/sim-verilator/Vtop_chip_verilator "$@"
