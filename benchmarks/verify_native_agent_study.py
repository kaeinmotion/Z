#!/usr/bin/env python3
"""Verify the second independent authoring study with a brute-force oracle."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def oracle(trial):
    if trial in (6, 7, 8):
        counts = [0] * 251
        for i in range(4096):
            counts[(3 * i * i + 17 * i + 11) % 251] += 1
        value = max(range(251), key=lambda index: (counts[index], -index))
        return f"{value}\n{counts[value]}\n"
    values = [(i * i + 3 * i + 7) % 97 for i in range(1000)]
    candidates = []
    for start in range(len(values)):
        end = start + 1
        while end < len(values) and values[end] > values[end - 1]:
            end += 1
        candidates.append((end - start, -start))
    length, negative_start = max(candidates)
    return f"{length}\n{-negative_start}\n"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--trial", type=int, choices=(2, 3, 4, 5, 6, 7, 8), default=2)
    args = parser.parse_args()
    study = ROOT / f"benchmarks/agent-study/attempt-{args.trial}"
    rust = shutil.which("rustc") or str(Path.home() / ".cargo/bin/rustc")
    with tempfile.TemporaryDirectory(prefix="z-agent-study-") as directory:
        work = Path(directory)
        commands = {
            "z": ["sh", ROOT / "tools/z_native.sh", study / "z/run.z", "-o"],
            "C": ["clang", "-O3", "-Wall", "-Wextra", "-Werror", study / "C/run.c", "-o"],
            "Rust": [rust, "-C", "opt-level=3", study / "Rust/run.rs", "-o"],
        }
        report = {}
        expected = oracle(args.trial)
        for language, command in commands.items():
            binary = work / language
            start = time.perf_counter()
            options = ["--json"] if language == "z" else []
            build = subprocess.run([*command, binary, *options], cwd=ROOT, capture_output=True, text=True)
            build_seconds = time.perf_counter() - start
            if build.returncode:
                report[language] = {"compiler_accepted": False, "correct": False,
                                    "build_seconds": build_seconds,
                                    "diagnostic": build.stdout.strip() or build.stderr.strip()}
                continue
            result = subprocess.run([binary], check=True, capture_output=True, text=True)
            if result.stdout != expected:
                raise RuntimeError(f"{language}: incorrect output {result.stdout!r}")
            report[language] = {"compiler_accepted": True, "correct": True,
                                "build_seconds": build_seconds}
        print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
