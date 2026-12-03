#!/usr/bin/env python3
"""Run riscv-tests on the Verilator simulator and compare against a baseline.

Each test ELF is run with obj_dir/Vcore, which reports PASS / FAIL / TIMEOUT
through its exit status. Results are compared with the baseline file:

  * a test that passed in the baseline and no longer passes is a REGRESSION
    (exit status 1),
  * a test that now passes but did not in the baseline is reported as NEWLY
    PASSING, so the baseline can be updated with --update-baseline.

Baseline format: one "<test> <PASS|FAIL|TIMEOUT>" per line; '#' starts a
comment.
"""

import argparse
import concurrent.futures
import fnmatch
import os
import subprocess
import sys

EXIT_STATUS = {0: "PASS", 1: "FAIL", 2: "TIMEOUT"}
DEFAULT_PATTERNS = ["rv32ui-p-*", "rv32um-p-*"]


def find_tests(tests_dir, patterns):
    names = []
    for name in sorted(os.listdir(tests_dir)):
        path = os.path.join(tests_dir, name)
        if name.endswith(".dump") or not os.path.isfile(path):
            continue
        if any(fnmatch.fnmatch(name, p) for p in patterns):
            names.append(name)
    return names


def run_one(sim, tests_dir, name, max_cycles):
    cmd = [sim, os.path.join(tests_dir, name), "--max-cycles", str(max_cycles)]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=600)
    except subprocess.TimeoutExpired:
        return name, "TIMEOUT", "wall-clock timeout"
    result = EXIT_STATUS.get(proc.returncode, "ERROR")
    detail = (proc.stdout.strip().splitlines() or [""])[-1]
    if result == "ERROR":
        detail = (proc.stderr.strip() or detail).splitlines()[-1]
    return name, result, detail


def read_baseline(path):
    baseline = {}
    if not os.path.exists(path):
        return baseline
    with open(path) as f:
        for line in f:
            line = line.split("#", 1)[0].strip()
            if line:
                name, result = line.split()
                baseline[name] = result
    return baseline


def write_baseline(path, results):
    with open(path, "w") as f:
        f.write("# Expected riscv-tests results for this core. Regenerate with\n")
        f.write("# `make update-baseline` after a change that makes more tests pass.\n")
        for name in sorted(results):
            f.write(f"{name} {results[name]}\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--sim", required=True, help="path to obj_dir/Vcore")
    ap.add_argument("--tests", required=True, help="directory of built riscv-tests")
    ap.add_argument("--baseline", required=True, help="baseline results file")
    ap.add_argument("--pattern", action="append",
                    help=f"test name glob (repeatable; default {DEFAULT_PATTERNS})")
    ap.add_argument("--max-cycles", type=int, default=100000)
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    ap.add_argument("--update-baseline", action="store_true",
                    help="write the current results to the baseline file")
    args = ap.parse_args()

    names = find_tests(args.tests, args.pattern or DEFAULT_PATTERNS)
    if not names:
        print(f"no tests found in {args.tests}", file=sys.stderr)
        return 2

    results, details = {}, {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = [pool.submit(run_one, args.sim, args.tests, n, args.max_cycles) for n in names]
        for fut in concurrent.futures.as_completed(futures):
            name, result, detail = fut.result()
            results[name], details[name] = result, detail

    width = max(len(n) for n in names)
    for name in names:
        print(f"{name:<{width}}  {results[name]:<7}  {details[name]}")

    counts = {}
    for r in results.values():
        counts[r] = counts.get(r, 0) + 1
    print("\n" + ", ".join(f"{counts[k]} {k}" for k in sorted(counts)) + f" of {len(names)}")

    if args.update_baseline:
        write_baseline(args.baseline, results)
        print(f"baseline written to {args.baseline}")
        return 0

    baseline = read_baseline(args.baseline)
    regressions = [n for n in names if baseline.get(n) == "PASS" and results[n] != "PASS"]
    improved = [n for n in names if results[n] == "PASS" and baseline.get(n) != "PASS"]
    if improved:
        print("\nNEWLY PASSING (run `make update-baseline` to record):")
        for n in improved:
            print(f"  {n}")
    if regressions:
        print("\nREGRESSIONS:")
        for n in regressions:
            print(f"  {n}: was PASS, now {results[n]} ({details[n]})")
        return 1
    print("\nno regressions against baseline")
    return 0


if __name__ == "__main__":
    sys.exit(main())
