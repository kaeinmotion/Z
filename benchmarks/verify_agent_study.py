#!/usr/bin/env python3
"""Verify recorded authoring attempts against the application output oracles."""

import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

from benchmarks.apps.compare import ROOT, reference

STUDY = ROOT / "benchmarks/agent-study/attempt-1"
TASKS = ("prime_count", "histogram", "grid_path")


def run(command):
    return subprocess.run(command, cwd=ROOT, capture_output=True, check=False)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--seed", action="store_true", help="also check Z with the legacy seed")
    args = parser.parse_args()
    results = {}
    with tempfile.TemporaryDirectory(prefix="z-agent-verify-") as directory:
        work = Path(directory)
        for task in TASKS:
            expected = reference(task)
            for language, extension in (("z", "z"), ("C", "c"), ("Rust", "rs")):
                source = STUDY / language / f"{task}.{extension}"
                binary = work / "program"
                generated = work / "generated.c"
                if language == "z":
                    proof = run(["./zbootstrap", source, "--verify-only", "--json"])
                    accepted = proof.returncode == 0
                    results[f"{language}/{task}"] = {"compiler_accepted": accepted}
                    if not accepted:
                        if not args.seed:
                            continue
                        seed = run(["./zc", source, "--emit-c", generated, "--json"])
                        if seed.returncode:
                            raise RuntimeError(f"Seed rejected {task}: {seed.stdout!r}")
                        results[f"{language}/{task}"]["seed_accepted"] = True
                    else:
                        emitted = run(["./zbootstrap", source, generated])
                        if emitted.returncode:
                            raise RuntimeError(f"C emission failed for {task}")
                    build = ["clang", "-std=c11", "-D_DEFAULT_SOURCE", "-O2",
                             "-Wno-parentheses-equality", "-Iruntime", generated,
                             "runtime/z_host.c", "-o", binary]
                elif language == "C":
                    build = ["clang", "-std=c11", "-O3", "-Wall", "-Wextra", "-Werror",
                             source, "-o", binary]
                else:
                    rustc = shutil.which("rustc") or str(Path.home() / ".cargo/bin/rustc")
                    build = [rustc, "-O", source, "-o", binary]
                compiled = run(build)
                if compiled.returncode:
                    raise RuntimeError(f"{language}/{task} failed to compile: {compiled.stderr!r}")
                execution = run([binary])
                if execution.returncode or execution.stdout != expected:
                    raise RuntimeError(f"{language}/{task} failed its output oracle")
                results.setdefault(f"{language}/{task}", {})["output_correct"] = True
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
