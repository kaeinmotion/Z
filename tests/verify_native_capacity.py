#!/usr/bin/env python3
"""Measure native source and IR capacity without modifying the checkout.

Run after make native-tools. Rejections are reported as capacity limits.
The 29/31-argument and 65/256-function cases must pass.
Use --require-native to make every rejection fail.
"""

import argparse
import json
from pathlib import Path
import os
import platform
import signal
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def run(command, timeout):
    start = time.monotonic()
    process = subprocess.Popen(
        command, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        start_new_session=True,
    )
    try:
        stdout, stderr = process.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        process.communicate()
        return {"status": "timeout", "seconds": round(time.monotonic() - start, 3)}, None
    result = subprocess.CompletedProcess(command, process.returncode, stdout, stderr)
    return {
        "status": "ok" if result.returncode == 0 else "rejected",
        "exit": result.returncode,
        "seconds": round(time.monotonic() - start, 3),
    }, result


def padded_source(size):
    prefix = "def main() -> i64:\n    print(42)\n    return 0\n"
    return prefix + "#" + "x" * (size - len(prefix.encode()) - 2) + "\n"


def instruction_source():
    # Each assignment lowers to a load, 16 constants, 16 adds, and a store.
    expression = "x" + " + 1" * 16
    return (
        "def main() -> i64:\n    x: i64 = 0\n"
        + f"    x = {expression}\n" * 140
        + "    print(x)\n    return 0\n"
    )


def wide_arity_source(arity):
    params = ", ".join(f"p{i}: i64" for i in range(arity))
    bindings = "".join(f"    v{i}: i64 = {i}\n" for i in range(arity))
    ascending = ", ".join(f"v{i}" for i in range(arity))
    descending = ", ".join(f"v{i}" for i in reversed(range(arity)))
    return f"""def edge({params}) -> i64:
    if p1 < p{arity - 1}:
        return p0
    else:
        return p1

def main() -> i64:
{bindings}    first: i64 = edge({ascending})
    second: i64 = edge({descending})
    print(first)
    print(second)
    return 0
"""


def function_count_source(count):
    # The entry point is last, exercising the highest supported function index.
    functions = (f"def func_{i}() -> i64:\n    return {i}\n\n" for i in range(count - 1))
    return "".join(functions) + f"def main() -> i64:\n    print(func_0())\n    print(func_{count - 2}())\n    return 0\n"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--timeout", type=float, default=120)
    parser.add_argument("--require-native", action="store_true")
    args = parser.parse_args()
    if args.timeout <= 0:
        parser.error("--timeout must be positive")
    target = {("Darwin", "arm64"): "arm64", ("Linux", "x86_64"): "x64"}.get(
        (platform.system(), platform.machine())
    )
    if target is None:
        parser.error("native capacity testing requires a supported platform")
    for executable in (ROOT / "zbootstrap", ROOT / ".z-native" / f"driver-{target}"):
        if not os.access(executable, os.X_OK):
            parser.error(f"missing {executable}; run make native-tools first")
    cases = {
        "source_65535": padded_source(65535),
        "source_65536": padded_source(65536),
        "source_70000": padded_source(70000),
        "instructions_over_4096": instruction_source(),
        "arity_29": wide_arity_source(29),
        "functions_65": function_count_source(65),
        "arity_31": wide_arity_source(31),
        "functions_256": function_count_source(256),
        "functions_512": function_count_source(512),
    }
    required = {"arity_29", "arity_31", "functions_65", "functions_256", "functions_512"}
    results = {}
    failed = False
    with tempfile.TemporaryDirectory(prefix="z-native-capacity-") as directory:
        work = Path(directory)
        for name, source in cases.items():
            path = work / f"{name}.z"
            path.write_text(source, encoding="utf-8")
            reference = work / f"{name}-reference"
            native = work / f"{name}-native"
            record = {"source_bytes": path.stat().st_size}
            proof, _ = run(["./zbootstrap", path, "--verify-only", "--json"], args.timeout)
            record["proof"] = proof
            if proof["status"] != "ok":
                failed = True
                results[name] = record
                continue
            build, _ = run(["./zbootstrap", path, work / f"{name}.c", reference], args.timeout)
            record["reference_build"] = build
            if build["status"] != "ok":
                failed = True
                results[name] = record
                continue
            ref_run, ref_result = run([reference], args.timeout)
            record["reference_run"] = ref_run
            native_build, _ = run(["sh", "tools/native_compile.sh", path, native], args.timeout)
            record["native_build"] = native_build
            if native_build["status"] == "ok":
                native_run, native_result = run([native], args.timeout)
                record["native_run"] = native_run
                matches = (
                    ref_result is not None and native_result is not None
                    and ref_result.returncode == native_result.returncode
                    and ref_result.stdout == native_result.stdout
                    and ref_result.stderr == native_result.stderr
                )
                record["matches"] = matches
                failed |= not matches
            else:
                failed |= args.require_native or name in required or native_build["status"] == "timeout"
            failed |= ref_run["status"] != "ok"
            results[name] = record
    print(json.dumps(results, indent=2))
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
