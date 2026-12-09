<!--
Copyright lowRISC and contributors (COSMIC project).
Licensed under the Apache License, Version 2.0, see LICENSE for details.
SPDX-License-Identifier: Apache-2.0
-->

# TestRIG Environment

This directory vendors the third-party tools used to run [TestRIG](https://github.com/CTSRD-CHERI/TestRIG) against the CVA6-CHERI core.

| Directory | Upstream | Purpose |
|-----------|----------|---------|
| `testrig/` | [CTSRD-CHERI/TestRIG](https://github.com/CTSRD-CHERI/TestRIG) | `testrig.py`, which starts and connects the components below |
| `qcvengine/` | [CTSRD-CHERI/QuickCheckVEngine](https://github.com/CTSRD-CHERI/QuickCheckVEngine) | Verification engine: generates tests and compares the two traces |
| `sail-cheri-riscv/` | [Capabilities-Limited/sail-cheri-riscv](https://github.com/Capabilities-Limited/sail-cheri-riscv) | Sail CHERI RISC-V model |
| `sail-cheri-riscv/sail-riscv/` | [CTSRD-CHERI/sail-riscv](https://github.com/CTSRD-CHERI/sail-riscv) | Base RISC-V Sail model that `sail-cheri-riscv` builds on |

Each directory is vendored with `util/vendor.py` from the matching `*.vendor.hjson` file, and the pinned revision is in the matching `*.lock.hjson` file.
Only the files the Nix build needs are vendored, listed in the `mapping` of each vendor file.
The revisions implement the RVY CHERI specification that the vendored CVA6-CHERI implements; update them together with `hw/vendor/cva6_cheri`.
`sail_riscv` is vendored into `sail-cheri-riscv/`, which `util/vendor.py` deletes before importing, so vendor `sail_cheri_riscv` first and `sail_riscv` after it.

## Running

The Sail model and QuickCheckVEngine are built by Nix from these sources (`nix/testrig.nix`, the flake package `testrig-tools`), so there is no separate setup.
`testrig_run.py` builds them the first time a test runs, which takes a few minutes; later runs reuse the result.
If both are already on the `PATH`, those are used instead.

From the repository root, inside the dev shell:

```sh
dvsim hw/ip/cva6_cheri/dv/cva6_testrig_sim_cfg.hjson -i cva6_testrig_arith_smoke --tool xcelium
```

dvsim builds the testbench (`hw/ip/cva6_cheri/dv/testrig`) and runs each test through `testrig_run.py`.
That script starts the simulation as an RVFI-DII server and runs `testrig.py`, which starts the Sail model and QuickCheckVEngine.
QuickCheckVEngine sends the same generated instruction sequences to both and compares their RVFI traces.

Tests choose what TestRIG runs with these run options:

| Option | Effect |
|--------|--------|
| `+testrig_suites=<names>` | Run only these suites, comma-separated (for example `arith,mem`) |
| `+testrig_exclude=<names>` | Skip these suites (default `unstructured,caprandom,caprvcrandom,csr,all`, see below) |
| `+testrig_tests=<n>` | Number of tests per suite |
| `+testrig_arch=<isa>` | ISA string for QuickCheckVEngine (default `rv64imfdczicsr_zifencei_xcheri`) |
| `+testrig_trace=<file>` | Replay this trace instead of generating tests; a relative path is taken from the repository root |

QuickCheckVEngine saves the shrunk counterexample of each failing test to `testrig_failures/` in the test's run directory.
QuickCheckVEngine draws its own random seed, so rerunning a dvsim seed generates different tests; only a saved counterexample reproduces a failure.
To replay one, run any test with `--run-opts +testrig_trace=<file>`:

```sh
dvsim hw/ip/cva6_cheri/dv/cva6_testrig_sim_cfg.hjson -i cva6_testrig_arith_smoke --tool xcelium \
  --run-opts +testrig_trace=<path to failure-*.S>
```

The Sail model is wrapped so that its `misa` matches the CVA6 configuration: B set, V clear and not writable.

## Known differences

`testrig.py` accepts ISA strings of the form `rv64i[m][s][a][f][d][c]` followed by `zicsr`, `zihpm`, `zifencei`, `zicond` and `xcheri`, in that order and separated by `_` (for example `rv64imfdczicsr_zifencei_xcheri`).
The default leaves out extensions on which Sail and CVA6 differ, and excludes the suites below; [#918](https://github.com/lowRISC/mocha/issues/918) tracks them.

| Left out | Difference |
|----------|------------|
| A | AMOs return different values and CVA6 reports no read mask for them; a store-conditional without a reservation traps on CVA6 only; CVA6 reports `lr.c` as a write |
| S | In the `pte` suite CVA6 reports a different `mem_addr` for a user-mode store with translation |
| Zihpm | Sail's performance counters always read 0, while CVA6's count events; this also covers the `csc_*`, `bsc_*` and `tsc` suites |
| `unstructured` | For a compressed instruction with nonzero upper 16 bits, Sail reports all 32 bits as `insn`, CVA6 only the low 16 |
| `caprandom` | `ypermc` results differ: the tag, and `mcause`/`mtval` of the trap |
| `caprvcrandom` | `c.slli` with a shift of 0 traps on Sail and executes on CVA6 |
| `csr`, `all` | Sail and CVA6 implement different PMP and HPM CSRs, such as `pmpaddr11` and `mhpmevent23` |

## Troubleshooting

- **`could not build the TestRIG tools with Nix`**: the Nix error is printed just before it in the test's `run.log`.
- **Nix cannot find `nix/testrig.nix` or the vendored sources**: a flake only sees files tracked by git, so new files must be added with `git add` first.
- **`No rule to make target 'sail-riscv/c_emulator/riscv_prelude.h'`** when Nix builds Sail: some vendored sources are not tracked by git.
  Run `git status --ignored hw/vendor/dv` and check that nothing under `sail-cheri-riscv/sail-riscv/` is listed.
- **`No Xcelium installation`, or `xrun` not found**: `$LOWRISC_EDA_CONFIG` is not set or doesn't list Xcelium. The shell prints a warning about this when it starts.
