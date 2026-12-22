#!/usr/bin/env python3
"""Build equivalent applications and check every run against independent oracles."""
import platform
from pathlib import Path
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
APPS = Path(__file__).resolve().parent
NAMES = ("prime_count", "histogram", "grid_path")
CLANG_FLAGS = ("-std=c11", "-D_DEFAULT_SOURCE", "-O3", "-march=native",
               "-flto=thin", "-Wno-parentheses-equality", "-Iruntime")
RUST_FLAGS = ("-C", "opt-level=3", "-C", "target-cpu=native", "-C", "lto=thin")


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


def first_version_line(command):
    try:
        result = subprocess.run([command, "--version"], cwd=ROOT, capture_output=True,
                                text=True, timeout=10, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if result.returncode:
        return None
    output = (result.stdout or result.stderr).strip()
    return output.splitlines()[0] if output else None


def repository_revision():
    try:
        result = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True,
                                text=True, timeout=10, check=False)
        revision = result.stdout.strip() if result.returncode == 0 else None
        dirty = subprocess.run(["git", "status", "--porcelain"], cwd=ROOT,
                               capture_output=True, text=True, timeout=10, check=False)
        return {"revision": revision, "dirty": bool(dirty.stdout.strip()) if dirty.returncode == 0 else None}
    except (OSError, subprocess.TimeoutExpired):
        return {"revision": None, "dirty": None}


def run_metadata(runs, rustc):
    clang = shutil.which("clang") or "clang"
    return {
        "platform": {"system": platform.system(), "release": platform.release(),
                     "machine": platform.machine(), "python": sys.version.split()[0]},
        "tools": {"clang": {"path": clang, "version": first_version_line(clang)},
                  "rustc": {"path": rustc, "version": first_version_line(rustc)},
                  "z_revision": repository_revision()},
        "commands": {"templates": {
            "z_native": ["sh", "tools/z_native.sh", "<source.z>", "-o", "<binary>", "--json"],
            "C": ["clang", *CLANG_FLAGS, "<source.c>", "-o", "<binary>"],
            "Rust": [rustc, *RUST_FLAGS, "<source.rs>", "-o", "<binary>"]},
            "clang_flags": list(CLANG_FLAGS), "rust_flags": list(RUST_FLAGS)},
        "runs": runs, "implementations": ["z-native", "C", "Rust"],
    }


if __name__ == "__main__":
    from compare_native import main
    main()
