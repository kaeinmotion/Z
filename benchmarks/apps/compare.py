#!/usr/bin/env python3
"""Build equivalent applications and check every run against independent oracles."""
import argparse
import json
from pathlib import Path
import random
import shutil
import statistics
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]
APPS = Path(__file__).resolve().parent
NAMES = ("prime_count", "histogram", "grid_path")


def reference(name):
    if name == "prime_count":
        sieve = bytearray(b"\x01") * 200001
        sieve[:2] = b"\x00\x00"
        for n in range(2, 448):
            if sieve[n]:
                sieve[n * n:200001:n] = b"\x00" * len(range(n * n, 200001, n))
        return f"{sum(sieve)}\n".encode()
    if name == "histogram":
        bins = [0] * 256
        for i in range(2000000):
            bins[(i * 73 + 19) % 256] += 1
        return ("".join(f"{v}\n" for v in bins) + f"{sum(bins)}\n").encode()
    # Each repetition starts a fresh path calculation. Only the last is printed.
    distances = [0] * 512
    for row in range(512):
        left = 0
        for col in range(512):
            cost = (row * 17 + col * 31 + 31) % 97 + 1
            best = left if row == 0 else distances[col]
            if row > 0 and col > 0:
                best = min(best, left)
            left = best + cost
            distances[col] = left
    return f"{distances[-1]}\n".encode()


def run(args, timeout=120):
    start = time.perf_counter()
    result = subprocess.run(list(map(str, args)), cwd=ROOT, capture_output=True, timeout=timeout)
    elapsed = time.perf_counter() - start
    if result.returncode:
        raise RuntimeError(f"{args}: {result.stderr.decode(errors='replace')} {result.stdout[:300]!r}")
    return result.stdout, elapsed


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--runs", type=int, default=7)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be positive")
    rustc = shutil.which("rustc") or str(Path.home() / ".cargo/bin/rustc")
    if not (ROOT / "zc").exists() or not (ROOT / "zbootstrap").exists():
        raise SystemExit("Run make bootstrap-compiler first.")
    clang = ["clang", "-std=c11", "-D_DEFAULT_SOURCE", "-O3", "-march=native",
             "-flto=thin", "-Wno-parentheses-equality", "-Iruntime"]
    results = {}
    rng = random.Random(42)
    with tempfile.TemporaryDirectory(prefix="z-app-comparison-") as directory:
        work = Path(directory)
        for name in NAMES:
            expected = reference(name)
            binaries = {}
            build_times = {}
            for language in ("z", "z-selfhost", "C", "Rust"):
                binary = work / f"{name}-{language}"
                start = time.perf_counter()
                if language in ("z", "z-selfhost"):
                    generated = work / f"{name}-{language}.c"
                    if language == "z":
                        report, _ = run(["./zc", APPS / f"{name}.z", "--emit-c", generated, "--json"])
                        if json.loads(report)["status"] != "proven":
                            raise RuntimeError(f"{name}: seed proof failed")
                    else:
                        run(["./zbootstrap", APPS / f"{name}.z", generated])
                    run([*clang, generated, "-o", binary])
                elif language == "C":
                    run([*clang, APPS / f"{name}.c", "-o", binary])
                else:
                    run([rustc, "-C", "opt-level=3", "-C", "target-cpu=native",
                         "-C", "lto=thin", APPS / f"{name}.rs", "-o", binary])
                build_times[language] = time.perf_counter() - start
                binaries[language] = binary
                output, _ = run([binary])
                if output != expected:
                    raise RuntimeError(f"{name} {language}: output differs from oracle")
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
                "output_lines": len(expected.splitlines()),
                "build_seconds": build_times,
                "median_run_seconds": {k: statistics.median(v) for k, v in samples.items()},
                "samples_seconds": samples,
            }
    report = {"runs": args.runs, "applications": results}
    encoded = json.dumps(report, indent=2)
    if args.output:
        args.output.write_text(encoded + "\n")
    print(encoded)


if __name__ == "__main__":
    main()
