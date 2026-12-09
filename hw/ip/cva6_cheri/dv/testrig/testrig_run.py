#!/usr/bin/env python3
# Copyright lowRISC and contributors (COSMIC project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
"""Run TestRIG against the CVA6 testbench that dvsim built.

dvsim calls this as the run command. Arguments of the form +testrig_<option>=<value> configure
TestRIG; every other argument is the simulator command line. The simulator is started as TestRIG's
implementation B, the Sail model as implementation A, and QuickCheckVEngine compares the two.

  +testrig_arch=<isa>      ISA string for QuickCheckVEngine (default DEFAULT_ARCH)
  +testrig_suites=<names>  Only run these QuickCheckVEngine suites (comma-separated)
  +testrig_exclude=<names> Skip these suites (default DEFAULT_EXCLUDE)
  +testrig_tests=<n>       Number of tests per suite
  +testrig_trace=<file>    Replay this trace instead of generating tests, such as a failure saved in
                           testrig_failures/ (a relative path is taken from the repository root)
"""

import os
import re
import shutil
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[5]
TESTRIG = REPO_ROOT / "hw" / "vendor" / "dv" / "testrig" / "testrig.py"
FAILURES_DIR = "testrig_failures"
SAIL = "cheri_riscv_rvfi_RV64"
QCVENGINE = "QCVEngine"
PORT_FILE = "testrig_port"
# A, S and Zihpm are left out, and these suites excluded, because Sail and CVA6 differ on them; see
# hw/vendor/dv/README.md.
DEFAULT_ARCH = "rv64imfdczicsr_zifencei_xcheri"
DEFAULT_EXCLUDE = "unstructured,caprandom,caprvcrandom,csr,all"
LISTEN_TIMEOUT_S = 300
# QCVEngine fails a test whose trace takes longer than this, in wall-clock time. Its 60 s default
# can fail a correct test on a loaded host; a hung core is caught by the testbench in cycles.
TEST_TIMEOUT_S = 600
EXIT_TIMEOUT_S = 300
TESTRIG_EXIT_TIMEOUT_S = 30
# dvsim stops reading a job's output at a very long line, such as testrig.py's usage error, which
# lists every ISA string it knows.
MAX_LINE_LEN = 1000
SUITE_RE = re.compile(r"^(\S+) -- .*:$")
PASSED_RE = re.compile(r"^\+\+\+ OK, passed (\d+) tests?\.$")
# Printed when every requested suite ran and passed; dvsim's pass pattern looks for it.
PASSED_MSG = "TESTRIG PASSED"


def stop(proc: subprocess.Popen) -> None:
    """Stop a process started in its own session, together with the processes it started."""
    if proc.poll() is None:
        os.killpg(proc.pid, signal.SIGTERM)
        try:
            proc.wait(timeout=60)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.wait()


def follow_output(testrig: subprocess.Popen, passed: dict[str, int], replays: list[str]) -> None:
    """Copy TestRIG's output to stdout, recording the tests each suite passed and the outcome of
    each replayed trace."""
    suite = None
    for line in testrig.stdout:
        line = line.rstrip("\n")
        print(line[:MAX_LINE_LEN], flush=True)
        if m := SUITE_RE.match(line):
            suite = m.group(1)
            passed.setdefault(suite, 0)
        elif (m := PASSED_RE.match(line)) and suite:
            passed[suite] = int(m.group(1))
        elif line in ("No Failure.", "Failure."):
            replays.append(line)


def check_results(passed: dict[str, int], replays: list[str], opts: dict) -> bool:
    """Return whether every requested suite, or the replayed trace, ran and passed."""
    if opts["trace"]:
        if replays != ["No Failure."]:
            print("ERROR: the trace did not replay without failure")
            return False
        return True
    expected = opts["suites"].split(",") if opts["suites"] else list(passed)
    if not expected:
        print("ERROR: no QuickCheckVEngine suite ran")
        return False
    failed = [s for s in expected if passed.get(s, 0) == 0]
    for s in failed:
        print(f"ERROR: suite {s} did not run, or passed no tests")
    return not failed


def find_tools() -> tuple[str, str]:
    """Return the Sail model and QCVEngine, from PATH or else built from the flake."""
    sail, qcvengine = shutil.which(SAIL), shutil.which(QCVENGINE)
    if sail and qcvengine:
        return sail, qcvengine
    # Nix builds the tools the first time, which takes a few minutes, and reuses them afterwards.
    print("Building the TestRIG tools with Nix, if not built yet", flush=True)
    result = subprocess.run(
        ["nix", "build", f"{REPO_ROOT}#testrig-tools", "--no-link", "--print-out-paths"],
        stdout=subprocess.PIPE,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        sys.exit("ERROR: could not build the TestRIG tools with Nix")
    bin_dir = Path(result.stdout.strip()) / "bin"
    return str(bin_dir / SAIL), str(bin_dir / QCVENGINE)


def main() -> int:
    opts = {
        "arch": DEFAULT_ARCH,
        "suites": None,
        "exclude": DEFAULT_EXCLUDE,
        "tests": None,
        "trace": None,
    }
    sim_cmd = []
    for arg in sys.argv[1:]:
        if arg.startswith("+testrig_"):
            key, _, value = arg[len("+testrig_") :].partition("=")
            if key not in opts:
                sys.exit(f"ERROR: unknown option {arg}")
            opts[key] = value
        else:
            sim_cmd.append(arg)
    if not sim_cmd:
        sys.exit("ERROR: no simulator command given")

    sail, qcvengine = find_tools()

    trace = None
    if opts["trace"]:
        trace = REPO_ROOT / opts["trace"]
        if not trace.is_file():
            sys.exit(f"ERROR: trace file {trace} not found")

    # QCVEngine saves the shrunk counterexample of each failing test here.
    failures = Path.cwd() / FAILURES_DIR
    failures.mkdir(exist_ok=True)

    # The testbench writes the port it listens on to this file once it is listening.
    port_file = Path.cwd() / PORT_FILE
    port_file.unlink(missing_ok=True)

    sim = subprocess.Popen(sim_cmd, start_new_session=True)
    try:
        deadline = time.time() + LISTEN_TIMEOUT_S
        while not port_file.exists():
            if sim.poll() is not None:
                print(f"ERROR: simulator exited with code {sim.returncode} before listening")
                return 1
            if time.time() > deadline:
                print(f"ERROR: simulator not listening after {LISTEN_TIMEOUT_S}s")
                return 1
            time.sleep(1)
        port = int(port_file.read_text())

        cmd = [
            sys.executable,
            str(TESTRIG),
            "-a",
            "sail",
            "--path-to-sail-riscv-dir",
            str(Path(sail).parent),
            "-b",
            "manual",
            "--implementation-B-port",
            str(port),
            "--path-to-QCVEngine",
            qcvengine,
            "-r",
            opts["arch"],
            "--no-support-misaligned",
            "--timeout",
            str(TEST_TIMEOUT_S),
            "--save-dir",
            str(failures),
        ]
        if trace:
            cmd += ["--trace-file", str(trace)]
        if opts["suites"]:
            names = "|".join(re.escape(s) for s in opts["suites"].split(","))
            cmd += ["--test-include-regex", f"^({names})$"]
        if opts["exclude"]:
            names = "|".join(re.escape(s) for s in opts["exclude"].split(","))
            cmd += ["--test-exclude-regex", f"^({names})$"]
        if opts["tests"]:
            cmd += ["-n", opts["tests"]]
        sys.stdout.flush()
        testrig = subprocess.Popen(
            cmd,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            errors="replace",
            env={**os.environ, "PYTHONUNBUFFERED": "1"},
            start_new_session=True,
        )
        passed, replays = {}, []
        follower = threading.Thread(target=follow_output, args=(testrig, passed, replays))
        follower.start()
        try:
            while testrig.poll() is None and sim.poll() is None:
                time.sleep(1)
            # TestRIG normally exits just after the simulation. If the testbench stopped early,
            # QCVEngine would wait for the rest of its trace until TEST_TIMEOUT_S.
            if testrig.poll() is None:
                try:
                    testrig.wait(timeout=TESTRIG_EXIT_TIMEOUT_S)
                except subprocess.TimeoutExpired:
                    print("ERROR: the simulator exited before TestRIG finished")
                    return 1
        finally:
            stop(testrig)
            follower.join()

        # The testbench ends the simulation once TestRIG has closed its connection.
        try:
            sim_rc = sim.wait(timeout=EXIT_TIMEOUT_S)
        except subprocess.TimeoutExpired:
            print(f"ERROR: simulator still running {EXIT_TIMEOUT_S}s after TestRIG finished")
            return 1
        # testrig.py exits with 0 when QCVEngine is killed by a signal, so check what ran instead.
        if testrig.returncode or sim_rc:
            print(f"ERROR: TestRIG exited with code {testrig.returncode}, simulator with {sim_rc}")
            return 1
        if not check_results(passed, replays, opts):
            return 1
        print(PASSED_MSG)
        return 0
    finally:
        stop(sim)


if __name__ == "__main__":
    sys.exit(main())
