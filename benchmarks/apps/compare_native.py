#!/usr/bin/env python3
"""Compare the native z compiler with C and Rust using independent output oracles."""
import argparse
import json
import platform
from pathlib import Path
import random
import shutil
import statistics
import tempfile
import time

if __package__:
    from .compare import APPS, ROOT, NAMES, CLANG_FLAGS, RUST_FLAGS, reference, run, first_version_line, repository_revision
else:
    from compare import APPS, ROOT, NAMES, CLANG_FLAGS, RUST_FLAGS, reference, run, first_version_line, repository_revision


def paired_speedup(samples, baseline="Rust", candidate="z-native"):
    """Report paired run ratios above one when z is faster."""
    if not samples[baseline] or len(samples[baseline]) != len(samples[candidate]):
        raise ValueError("Paired samples must have equal nonzero lengths")
    if any(value <= 0 for value in (*samples[baseline], *samples[candidate])):
        raise ValueError("Run times must be positive")
    ratios = [base / candidate_time for base, candidate_time in
              zip(samples[baseline], samples[candidate])]
    return {"median": statistics.median(ratios),
            "candidate_wins": sum(ratio > 1 for ratio in ratios),
            "pairs": len(ratios)}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--runs", type=int, default=7)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be positive")
    clang = shutil.which("clang")
    rust = shutil.which("rustc") or str(Path.home() / ".cargo/bin/rustc")
    if not clang or not shutil.which(rust):
        parser.error("clang and rustc are required for the comparison")
    rng = random.Random(42)
    results = {}
    with tempfile.TemporaryDirectory(prefix="z-native-bench-") as directory:
        work = Path(directory)
        for name in NAMES:
            expected = reference(name)
            commands = {
                "z-native": ["sh", "tools/z_native.sh", APPS / f"{name}.z", "-o"],
                "C": [clang, *CLANG_FLAGS, APPS / f"{name}.c", "-o"],
                "Rust": [rust, *RUST_FLAGS, APPS / f"{name}.rs", "-o"],
            }
            binaries, builds = {}, {}
            for language, command in commands.items():
                binary = work / f"{name}-{language}"
                start = time.perf_counter()
                run([*command, binary, *(["--json"] if language == "z-native" else [])])
                builds[language] = time.perf_counter() - start
                binaries[language] = binary
                if run([binary])[0] != expected:
                    raise RuntimeError(f"{name} {language}: incorrect output")
            samples = {language: [] for language in binaries}
            for _ in range(args.runs):
                order = list(binaries)
                rng.shuffle(order)
                for language in order:
                    output, elapsed = run([binaries[language]])
                    if output != expected:
                        raise RuntimeError(f"{name} {language}: inconsistent output")
                    samples[language].append(elapsed)
            results[name] = {
                "correct": True,
                "build_seconds": builds,
                "median_run_seconds": {k: statistics.median(v) for k, v in samples.items()},
                "samples_seconds": samples,
                "paired_speedup_vs_rust": paired_speedup(samples),
            }
    report = {
        "metadata": {
            "platform": platform.platform(), "machine": platform.machine(),
            "revision": repository_revision(), "clang": first_version_line(clang),
            "rustc": first_version_line(rust), "clang_flags": CLANG_FLAGS,
            "rust_flags": RUST_FLAGS, "runs": args.runs,
            "z_command": "sh tools/z_native.sh <source.z> -o <binary>",
            "timing": "one warmup, then shuffled process runs including output capture",
        },
        "applications": results,
    }
    encoded = json.dumps(report, indent=2) + "\n"
    if args.output:
        args.output.write_text(encoded)
    print(encoded, end="")


if __name__ == "__main__":
    main()
