#!/usr/bin/env python
# Copyright lowRISC and contributors (COSMIC project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

"""Build the Verilator simulation model.

Verilating and then compiling the model takes roughly a GB per job, so it gets
a fraction of $MOCHA_JOBS (default: every core) rather than all of it.
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import lib

CORE = "lowrisc:mocha:top_chip_verilator"


def main() -> None:
    parser = lib.parser(__doc__)
    parser.add_argument(
        "--jobs-divisor",
        type=int,
        default=4,
        metavar="N",
        help="divide $MOCHA_JOBS by N (default: %(default)s; releases use 2)",
    )
    parser.add_argument(
        "--traced",
        action="store_true",
        help="build with tracing enabled, for the nightly slow tests",
    )
    parser.add_argument(
        "--static",
        action="store_true",
        help="link the model statically for increased portability",
    )
    # Anything this parser does not recognise is passed straight to fusesoc.
    args, fusesoc_args = parser.parse_known_args()

    jobs = max(1, lib.jobs() // max(1, args.jobs_divisor))

    verilator_options = []
    extra_flags = []
    if args.traced:
        verilator_options += [f"-j {jobs}", "--threads 2"]
        extra_flags.append(f"--make_options=-j {jobs}")
    if args.static:
        # The libelf.a the devshell links is elfutils', which needs zlib and
        # zstd. fusesoc splits options on spaces, hence one -LDFLAGS per flag.
        verilator_options += ["-LDFLAGS -static", "-LDFLAGS -lz", "-LDFLAGS -lzstd"]
    if verilator_options:
        extra_flags.insert(0, f"--verilator_options={' '.join(verilator_options)}")

    if not args.dry_run:
        print(f"Building the Verilator model with {jobs} job(s).")

    lib.run(
        "fusesoc",
        "--cores-root=.",
        "run",
        "--target=sim",
        "--tool=verilator",
        "--setup",
        "--build",
        CORE,
        *extra_flags,
        *fusesoc_args,
        env={"MAKEFLAGS": f"-j{jobs}"},
        dry_run=args.dry_run,
    )


if __name__ == "__main__":
    main()
