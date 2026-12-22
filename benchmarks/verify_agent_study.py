#!/usr/bin/env python3
"""Verify recorded authoring attempts against the application output oracles."""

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
    results = {}
    with tempfile.TemporaryDirectory(prefix="z-agent-verify-") as directory:
        work = Path(directory)
        for task in TASKS:
            expected = reference(task)
            for language, extension in (("z", "z"), ("C", "c"), ("Rust", "rs")):
                source = STUDY / language / f"{task}.{extension}"
                binary = work / "program"
                if language == "z":
                    proof = run(["sh", "tools/z_native.sh", source, "--verify-only", "--json"])
                    results[f"{language}/{task}"] = {"compiler_accepted": proof.returncode == 0}
                    if proof.returncode:
                        continue
                    build = ["sh", "tools/z_native.sh", source, "-o", binary, "--json"]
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
