#!/usr/bin/env python3
"""Check all implementations on smaller and boundary-sized workloads."""
import argparse
import json
import math
from pathlib import Path
import re
import shutil
import tempfile

from compare import APPS, ROOT, run


def prime_reference(limit):
    sieve = bytearray(b"\x01") * (limit + 1)
    sieve[:2] = b"\x00\x00"
    for n in range(2, math.isqrt(limit) + 1):
        if sieve[n]:
            sieve[n * n:limit + 1:n] = b"\x00" * len(range(n * n, limit + 1, n))
    return f"{sum(sieve)}\n".encode()


def histogram_reference(count):
    bins = [0] * 256
    for i in range(count):
        bins[(i * 73 + 19) % 256] += 1
    return ("".join(f"{x}\n" for x in bins) + f"{sum(bins)}\n").encode()


def grid_reference(size, repeats):
    row_costs = [0] * size
    for repeat in range(repeats):
        for row in range(size):
            left = 0
            for col in range(size):
                cost = (row * 17 + col * 31 + repeat) % 97 + 1
                if row == 0:
                    best = left
                elif col == 0:
                    best = row_costs[col]
                else:
                    best = min(left, row_costs[col])
                left = best + cost
                row_costs[col] = left
    return f"{row_costs[-1]}\n".encode()


def scenario(name, value):
    if name == "prime_count":
        replacements = {"200001": str(value + 1), "200000": str(value),
                        "448": str(max(3, math.isqrt(value) + 1))}
        expected = prime_reference(value)
    elif name == "histogram":
        replacements = {"2000000": str(value)}
        expected = histogram_reference(value)
    else:
        size, repeats = value
        replacements = {"512": str(size), "511": str(size - 1), "32": str(repeats)}
        expected = grid_reference(size, repeats)
    return replacements, expected


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--include-seed", action="store_true")
    args = parser.parse_args()
    rustc = shutil.which("rustc") or str(Path.home() / ".cargo/bin/rustc")
    cases = {"prime_count": (2, 10000), "histogram": (1, 12345),
             "grid_path": ((1, 1), (37, 3))}
    with tempfile.TemporaryDirectory(prefix="z-app-cases-") as directory:
        work = Path(directory)
        for name, values in cases.items():
            for value in values:
                replacements, expected = scenario(name, value)
                pattern = re.compile(r"\b(?:" + "|".join(replacements) + r")\b")
                for extension in ("z", "c", "rs"):
                    source = (APPS / f"{name}.{extension}").read_text()
                    source = pattern.sub(lambda m: replacements[m.group()], source)
                    (work / f"input.{extension}").write_text(source)
                compilers = ["z-selfhost", "C", "Rust"] + (["z"] if args.include_seed else [])
                for compiler in compilers:
                    binary = work / "program"
                    generated = work / "generated.c"
                    if compiler in ("z", "z-selfhost"):
                        if compiler == "z":
                            report, _ = run(["./zc", work / "input.z", "--emit-c", generated, "--json"])
                            if json.loads(report)["status"] != "proven":
                                raise RuntimeError("Seed proof failed")
                        else:
                            run(["./zbootstrap", work / "input.z", generated])
                        run(["clang", "-std=c11", "-D_DEFAULT_SOURCE", "-O2", "-Iruntime",
                             "-Wno-parentheses-equality", generated, "-o", binary])
                    elif compiler == "C":
                        run(["clang", "-std=c11", "-O2", work / "input.c", "-o", binary])
                    else:
                        run([rustc, "-C", "opt-level=2", work / "input.rs", "-o", binary])
                    output, _ = run([binary])
                    if output != expected:
                        raise RuntimeError(f"{name} {value} {compiler} disagreed with oracle")
                print(f"PASS {name} {value}: {len(compilers)} compilers")


if __name__ == "__main__":
    main()
